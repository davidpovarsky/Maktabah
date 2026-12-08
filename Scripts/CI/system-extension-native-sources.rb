# Deterministic native dependency overlays for the original system hosts.
# Never edits the shared dependency installation or disables extension API checks.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'pathname'
require 'time'

module MaktabahSystemNativeSources
  MANIFEST = 'Vendor/SefariaMobile/Integration/Patches/native-extension-compatibility-expo58-host-v3.json'.freeze
  OUTPUT = 'Pods/MaktabahSystemSources'.freeze
  PHASE = '[Maktabah] Verify Original Native Sources'.freeze

  module_function

  def require!(condition, message)
    raise message unless condition
  end

  def bytes(path)
    path = Pathname.new(path)
    require!(path.file? && !path.symlink?, "Missing or linked original native input: #{path}")
    File.binread(path)
  end

  def digest(value)
    Digest::SHA256.hexdigest(value)
  end

  def relative_path(value)
    require!(value.is_a?(String) && !value.empty?, 'Missing native source path')
    path = Pathname.new(value)
    require!(!path.absolute? && !path.each_filename.any? { |part| part == '..' || part == '.' },
             "Unsafe native source path: #{value}")
    path
  end

  def transform(original, rule)
    require!(digest(original) == rule.fetch('inputSHA256'), 'Original native source hash changed')
    replacements = rule.fetch('replacements') do
      [{ 'before' => rule.fetch('before'), 'after' => rule.fetch('after'), 'occurrences' => 1 }]
    end
    require!(replacements.is_a?(Array) && !replacements.empty?, 'No exact native connection points')
    output = original.dup
    replacements.each do |step|
      before = step.fetch('before').b
      after = step.fetch('after').b
      count = step.fetch('occurrences')
      require!(count.is_a?(Integer) && (1..20).cover?(count) && !before.empty? &&
               output.scan(Regexp.new(Regexp.escape(before))).length == count,
               'Original native connection point is missing or ambiguous')
      output = output.gsub(before, after)
    end
    require!(digest(output) == rule.fetch('outputSHA256'), 'Generated native source hash differs')
    output
  end

  def source_sha(root)
    output, status = Open3.capture2('git', '-C', root.to_s, 'rev-parse', 'HEAD')
    value = output.strip
    require!(status.success? && value.match?(/\A[0-9a-f]{40}\z/), 'Missing exact native source commit')
    value
  end

  def resolved_identities(installer)
    installer.pod_targets.to_h do |target|
      spec = target.root_spec
      [spec.name, { 'version' => spec.version.to_s, 'checksum' => spec.checksum }]
    end
  end

  def admission(root, identities = nil)
    root = Pathname.new(root).realpath
    manifest_raw = bytes(root.join(MANIFEST))
    manifest = JSON.parse(manifest_raw)
    require!(manifest.fetch('schema') == 'maktabah.native-extension-overlays/2', 'Unknown native overlay schema')
    upstream = root.join('Vendor/SefariaMobile/Upstream')
    require!(digest(bytes(upstream.join('package-lock.json'))) == manifest.fetch('packageLockSHA256'),
             'Original JavaScript dependency lock changed')
    lock = bytes(root.join('Pods/Manifest.lock')) if identities.nil?
    package_roots = manifest.fetch('packages').to_h do |name, item|
      relative_path(name)
      case item.fetch('origin')
      when 'npm'
        package = upstream.join('node_modules', relative_path(item.fetch('path'))).realpath
        raw = bytes(package.join('package.json'))
        require!(digest(raw) == item.fetch('manifestSHA256') &&
                 JSON.parse(raw).fetch('version') == item.fetch('version'),
                 "Original native dependency package changed: #{name}")
      when 'cocoapods'
        package = root.join('Pods', relative_path(item.fetch('path'))).realpath
        if identities
          actual = identities.fetch(name)
          versions, checksums = [actual.fetch('version')], [actual.fetch('checksum')]
        else
          versions = lock.scan(/^  - #{Regexp.escape(name)} \(([^)\n]+)\)/).flatten
          checksums = lock.scan(/^  #{Regexp.escape(name)}: ([0-9a-f]{40})$/).flatten
        end
        require!(versions == [item.fetch('version')] && checksums == [item.fetch('podspecChecksum')],
                 "Original CocoaPods dependency identity changed: #{name}")
      else
        raise "Unsupported original package owner: #{name}"
      end
      [name, package]
    end
    support = manifest.fetch('supportingFiles').map do |item|
      path = package_roots.fetch(item.fetch('package')).join(relative_path(item.fetch('path')))
      actual = digest(bytes(path))
      require!(actual == item.fetch('sha256'), "Original extension-safe helper changed: #{path}")
      { 'path' => path.to_s, 'sha256' => actual }
    end
    rules = manifest.fetch('files')
    require!(rules.is_a?(Array) && !rules.empty?, 'No original native overlay rules')
    identities = rules.map { |rule| [rule.fetch('package'), rule.fetch('path')] }
    require!(identities.uniq.length == rules.length, 'Duplicate native overlay path')
    entries = rules.map do |rule|
      name = rule.fetch('package')
      relative = relative_path(rule.fetch('path'))
      source = package_roots.fetch(name).join(relative)
      output = root.join(OUTPUT, name, relative)
      raw = bytes(source)
      { 'target' => rule.fetch('podTarget'), 'source' => source.to_s, 'output' => output.to_s,
        'inputSHA256' => digest(raw), 'outputSHA256' => rule.fetch('outputSHA256'),
        'dependencies' => rule.fetch('buildDependencies', []),
        'headerSearchPaths' => rule.fetch('headerSearchPaths', []), 'content' => transform(raw, rule) }
    end
    { 'root' => root, 'manifestSHA256' => digest(manifest_raw), 'supportingFiles' => support, 'entries' => entries }
  end

  def owned_directory(root, directory)
    root = Pathname.new(root)
    directory = Pathname.new(directory)
    require!(root.directory? && !root.symlink?, 'Native output owner is not a regular directory')
    relative = directory.relative_path_from(root)
    relative_path(relative.to_s) unless relative.to_s == '.'
    cursor = root
    relative.each_filename do |part|
      next if part == '.'
      cursor = cursor.join(part)
      require!(!cursor.symlink?, "Linked native output directory: #{cursor}")
      FileUtils.mkdir(cursor) unless cursor.exist?
      require!(cursor.directory?, "Native output parent is not a directory: #{cursor}")
    end
  end

  def write_owned_file(path, content)
    path = Pathname.new(path)
    require!(!path.symlink? && (!path.exist? || path.file?), "Linked or nonregular native output: #{path}")
    return if path.file? && File.binread(path) == content
    temporary = Pathname.new("#{path}.tmp.#{$$}")
    created = false
    begin
      File.open(temporary, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
        created = true
        file.binmode
        file.write(content)
        file.flush
        file.fsync
      end
      File.rename(temporary, path)
    ensure
      File.unlink(temporary) if created && temporary.file? && !temporary.symlink?
    end
  end

  def source_build_file(target, entry)
    candidates = target.source_build_phase.files.select do |item|
      reference = item.file_ref
      next false unless reference
      path = reference.real_path.expand_path.to_s
      path == entry.fetch('source') || path == entry.fetch('output') ||
        (File.exist?(path) && File.realpath(path) == entry.fetch('source'))
    end
    require!(candidates.length == 1, "Original source membership is missing or ambiguous for #{entry.fetch('target')}")
    candidates.first
  end

  # CocoaPods 1.17 stabilizes only target UUIDs but Xcodeproj resets the
  # allocation bookkeeping. Its fast sequential allocator can then reuse IDs
  # when post-install additions exhaust the remaining pool. Use the original
  # Xcodeproj collision-aware allocator for this generated project instance.
  def prepare_project_allocator!(project)
    allocator = Xcodeproj::Project.instance_method(:generate_available_uuid_list)
    project.define_singleton_method(:generate_available_uuid_list, allocator)
  end

  def install!(installer, root)
    data = admission(root, resolved_identities(installer))
    root = data.fetch('root')
    project = installer.pods_project
    prepare_project_allocator!(project)
    records = data.fetch('entries')
    bindings = records.map do |entry|
      target = project.native_targets.find { |item| item.name == entry.fetch('target') }
      require!(target, "Missing original native target: #{entry.fetch('target')}")
      [target, source_build_file(target, entry), entry]
    end
    group = project.main_group.groups.find { |item| item.display_name == 'Maktabah System Native Sources' } ||
      project.main_group.new_group('Maktabah System Native Sources')
    bindings.each do |target, build_file, entry|
      output = Pathname.new(entry.fetch('output'))
      owned_directory(root.join('Pods'), output.dirname)
      write_owned_file(output, entry.fetch('content'))
      relative = output.relative_path_from(project.path.dirname).to_s
      reference = group.files.find { |item| item.path == relative }
      unless reference
        reference = project.new(Xcodeproj::Project::Object::PBXFileReference)
        reference.path = relative
        reference.source_tree = 'SOURCE_ROOT'
        reference.last_known_file_type = { '.m' => 'sourcecode.c.objc', '.mm' => 'sourcecode.cpp.objcpp',
          '.swift' => 'sourcecode.swift' }.fetch(output.extname)
        group.children << reference
      end
      build_file.file_ref = reference
      entry.fetch('dependencies').each do |name|
        dependency = project.native_targets.find { |item| item.name == name }
        require!(dependency && dependency != target, "Missing original helper product: #{name}")
        target.add_dependency(dependency) unless target.dependencies.any? { |item| item.target == dependency }
      end
      unless entry.fetch('headerSearchPaths').empty?
        target.build_configurations.each do |configuration|
          previous = Array(configuration.build_settings['HEADER_SEARCH_PATHS'])
          configuration.build_settings['HEADER_SEARCH_PATHS'] =
            (previous + ['$(inherited)'] + entry.fetch('headerSearchPaths')).uniq
        end
      end
      phase = target.shell_script_build_phases.find { |item| item.name == PHASE } ||
        target.new_shell_script_build_phase(PHASE)
      phase.shell_path = '/bin/sh'
      phase.shell_script = 'set -eu' + "\n" +
        '/usr/bin/ruby "$PODS_ROOT/../Scripts/CI/system-extension-native-sources.rb" --verify "$PODS_ROOT/.."' + "\n"
      phase.show_env_vars_in_log = '0'
      phase.always_out_of_date = '1'
      target.build_phases.delete(phase)
      target.build_phases.insert(0, phase)
    end
    report = { 'schema' => 'maktabah.native-extension-overlay-receipt/1', 'sourceSHA' => source_sha(root),
      'manifestSHA256' => data.fetch('manifestSHA256'), 'generatorSHA256' => digest(bytes(__FILE__)),
      'supportingFiles' => data.fetch('supportingFiles'),
      'files' => records.map { |entry| entry.reject { |key, _| key == 'content' } },
      'originalDependencyEdited' => false, 'extensionAPIChecksDisabled' => false,
      'nativeRuntimeExecuted' => false }
    write_owned_file(root.join(OUTPUT, 'receipt.json'), (JSON.pretty_generate(report) + "\n").b)
    verify_project!(installer, root)
  end

  def verify!(root, identities = nil)
    data = admission(root, identities)
    root = data.fetch('root')
    report = JSON.parse(bytes(root.join(OUTPUT, 'receipt.json')))
    expected_files = data.fetch('entries').map { |entry| entry.reject { |key, _| key == 'content' } }
    require!(report.fetch('schema') == 'maktabah.native-extension-overlay-receipt/1' &&
             report.fetch('sourceSHA') == source_sha(root) &&
             report.fetch('manifestSHA256') == data.fetch('manifestSHA256') &&
             report.fetch('generatorSHA256') == digest(bytes(__FILE__)) &&
             report.fetch('supportingFiles') == data.fetch('supportingFiles') &&
             report.fetch('files') == expected_files &&
             report.fetch('originalDependencyEdited') == false &&
             report.fetch('extensionAPIChecksDisabled') == false, 'Native overlay receipt or source binding changed')
    data.fetch('entries').each do |entry|
      require!(digest(bytes(entry.fetch('output'))) == entry.fetch('outputSHA256'),
               'Generated native compiler input changed')
    end
    data
  end

  def verify_project!(installer, root)
    data = verify!(root, resolved_identities(installer))
    data.fetch('entries').each do |entry|
      target = installer.pods_project.native_targets.find { |item| item.name == entry.fetch('target') }
      require!(target, 'Original native target disappeared')
      build_file = source_build_file(target, entry)
      entry.fetch('dependencies').each do |name|
        require!(target.dependencies.any? { |item| item.target && item.target.name == name },
                 'Original helper product dependency is missing')
      end
      target.build_configurations.each do |configuration|
        actual = Array(configuration.build_settings['HEADER_SEARCH_PATHS'])
        require!((entry.fetch('headerSearchPaths') - actual).empty?,
                 'Original helper public header path is missing')
      end
      require!(build_file.file_ref.real_path.expand_path.to_s == entry.fetch('output'),
               'Native target is not bound to the verified source overlay')
      require!(target.shell_script_build_phases.count { |item| item.name == PHASE } == 1,
               'Native source verification phase missing or duplicated')
    end
    true
  end
end

if $PROGRAM_NAME == __FILE__
  abort 'Usage: system-extension-native-sources.rb --verify PROJECT_ROOT' unless ARGV.length == 2 && ARGV[0] == '--verify'
  MaktabahSystemNativeSources.verify!(ARGV[1])
  puts 'Original native sources and generated extension compatibility overlay verified.'
end
