# Deterministic native dependency overlays for the original system hosts.
# Never edits the shared dependency installation or disables extension API checks.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'pathname'
require 'time'

module MaktabahSystemNativeSources
  MANIFEST = 'Vendor/SefariaMobile/Integration/Patches/native-extension-compatibility-v1.json'.freeze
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
    before = rule.fetch('before').b
    after = rule.fetch('after').b
    require!(!before.empty? && original.scan(Regexp.new(Regexp.escape(before))).length == 1,
             'Original native connection point is missing or ambiguous')
    output = original.sub(before, after)
    require!(digest(output) == rule.fetch('outputSHA256'), 'Generated native source hash differs')
    output
  end

  def source_sha(root)
    output, status = Open3.capture2('git', '-C', root.to_s, 'rev-parse', 'HEAD')
    value = output.strip
    require!(status.success? && value.match?(/\A[0-9a-f]{40}\z/), 'Missing exact native source commit')
    value
  end

  def admission(root)
    root = Pathname.new(root).realpath
    manifest_path = root.join(MANIFEST)
    manifest_raw = bytes(manifest_path)
    manifest = JSON.parse(manifest_raw)
    require!(manifest.fetch('schema') == 'maktabah.native-extension-overlays/1', 'Unknown native overlay schema')
    upstream = root.join('Vendor/SefariaMobile/Upstream')
    require!(digest(bytes(upstream.join('package-lock.json'))) == manifest.fetch('packageLockSHA256'),
             'Original JavaScript dependency lock changed')
    package = upstream.join('node_modules', relative_path(manifest.fetch('package'))).realpath
    package_raw = bytes(package.join('package.json'))
    require!(digest(package_raw) == manifest.fetch('packageManifestSHA256') &&
             JSON.parse(package_raw).fetch('version') == manifest.fetch('version'),
             'Original native dependency package changed')
    support = manifest.fetch('supportingFiles').map do |item|
      path = package.join(relative_path(item.fetch('path')))
      actual = digest(bytes(path))
      require!(actual == item.fetch('sha256'), "Original extension-safe helper changed: #{path}")
      { 'path' => path.to_s, 'sha256' => actual }
    end
    rules = manifest.fetch('files')
    require!(rules.is_a?(Array) && !rules.empty?, 'No original native overlay rules')
    require!(rules.map { |rule| rule.fetch('path') }.uniq.length == rules.length, 'Duplicate native overlay path')
    entries = rules.map do |rule|
      relative = relative_path(rule.fetch('path'))
      source = package.join(relative)
      output = root.join(OUTPUT, manifest.fetch('package'), relative)
      raw = bytes(source)
      { 'target' => rule.fetch('podTarget'), 'source' => source.to_s, 'output' => output.to_s,
        'inputSHA256' => digest(raw), 'outputSHA256' => rule.fetch('outputSHA256'),
        'content' => transform(raw, rule) }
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

  def install!(installer, root)
    data = admission(root)
    root = data.fetch('root')
    project = installer.pods_project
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
        reference.last_known_file_type = output.extname == '.mm' ? 'sourcecode.cpp.objcpp' : 'sourcecode.c.objc'
        group.children << reference
      end
      build_file.file_ref = reference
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

  def verify!(root)
    data = admission(root)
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
    data = verify!(root)
    data.fetch('entries').each do |entry|
      target = installer.pods_project.native_targets.find { |item| item.name == entry.fetch('target') }
      require!(target, 'Original native target disappeared')
      build_file = source_build_file(target, entry)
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
