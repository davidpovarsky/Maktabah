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

  # The original React-Core facade can be a CocoaPods aggregate when its
  # authenticated implementation is the prebuilt React.xcframework.
  def helper_target(project, target, name)
    candidates = project.targets.select { |item| item.name == name }
    require!(candidates.length == 1 && candidates.first != target &&
             %w[PBXNativeTarget PBXAggregateTarget].include?(candidates.first.isa),
             "Missing or ambiguous original helper target: #{name}")
    candidates.first
  end

  def react_prebuilt_header_projection(root, manifest)
    facade_path = root.join('Pods/Local Podspecs/React-Core.podspec.json')
    facade_raw = bytes(facade_path)
    facade = JSON.parse(facade_raw)
    return nil unless facade.fetch('dependencies', {}).key?('React-Core-prebuilt')
    provider_path = root.join('Pods/Local Podspecs/React-Core-prebuilt.podspec.json')
    provider_raw = bytes(provider_path)
    provider = JSON.parse(provider_raw)
    version = manifest.fetch('packages').fetch('react-native').fetch('version')
    require!(facade.fetch('name') == 'React-Core' && facade.fetch('version') == version &&
             facade.fetch('dependencies') == { 'React-Core-prebuilt' => [] } &&
             provider.fetch('name') == 'React-Core-prebuilt' && provider.fetch('version') == version &&
             provider.fetch('vendored_frameworks') == 'React.xcframework' &&
             provider.fetch('dependencies') == { 'ReactNativeDependencies' => [] },
             'Original React prebuilt helper identities changed')
    original = manifest.fetch('supportingFiles').select do |item|
      item.fetch('package') == 'react-native' && item.fetch('path') == 'React/Base/RCTUtils.h'
    end
    require!(original.length == 1, 'Original React helper header is missing or ambiguous')
    expected = original.first.fetch('sha256')
    framework = root.join('Pods/React-Core-prebuilt/React.xcframework')
    info_path = framework.join('Info.plist')
    info_raw = bytes(info_path)
    output, status = Open3.capture2e('/usr/bin/plutil', '-convert', 'json', '-o', '-', info_path.to_s)
    require!(status.success?, 'Original React XCFramework metadata is unreadable')
    libraries = JSON.parse(output).fetch('AvailableLibraries')
    require!(libraries.length == 2 &&
             libraries.map { |item| item['SupportedPlatformVariant'] }.sort_by(&:to_s) == [nil, 'simulator'] &&
             libraries.all? { |item| item.fetch('SupportedPlatform') == 'ios' &&
               item.fetch('LibraryPath') == 'React.framework' },
             'Original React helper platform slices changed')
    headers = libraries.map do |item|
      path = framework.join(relative_path(item.fetch('LibraryIdentifier')), 'React.framework/Headers/RCTUtils.h')
      actual = digest(bytes(path))
      require!(actual == expected, 'Original prebuilt React helper header changed')
      { 'path' => path.to_s, 'sha256' => actual }
    end
    public_header = root.join('Pods/Headers/Public/React-Core/React/RCTUtils.h')
    if public_header.exist? || public_header.symlink?
      require!(digest(bytes(public_header.realpath)) == expected,
               'Original React public helper header conflicts with its prebuilt provider')
    end
    copy_path = root.join('Pods/Target Support Files/React-Core-prebuilt/React-Core-prebuilt-xcframeworks.sh')
    copy_raw = bytes(copy_path)
    invocation = 'install_xcframework "${PODS_ROOT}/React-Core-prebuilt/React.xcframework" "React-Core-prebuilt" "framework"'
    require!(copy_raw.lines.grep(/^install_xcframework /).length == 1 &&
             copy_raw.lines.any? { |line| line.start_with?(invocation + ' ') },
             'Original React XCFramework copy input changed')
    { 'helper' => 'React-Core', 'provider' => 'React-Core-prebuilt', 'version' => version,
      'declaredHeaderSearchPath' => '$(PODS_ROOT)/Headers/Public/React-Core',
      'frameworkSearchPath' => '$(PODS_XCFRAMEWORKS_BUILD_DIR)/React-Core-prebuilt',
      'specifications' => [{ 'path' => facade_path.to_s, 'sha256' => digest(facade_raw) },
                           { 'path' => provider_path.to_s, 'sha256' => digest(provider_raw) }],
      'frameworkInfo' => { 'path' => info_path.to_s, 'sha256' => digest(info_raw) },
      'headers' => headers, 'publicHeaderPresent' => public_header.exist?,
      'copyScript' => { 'path' => copy_path.to_s, 'sha256' => digest(copy_raw) } }
  end

  def verify_helper_projection!(project, dependency, projection)
    if dependency.name == 'React-Core' && dependency.isa == 'PBXAggregateTarget'
      require!(projection, 'Original React aggregate has no verified header provider')
    end
    return unless projection
    provider = helper_target(project, dependency, projection.fetch('provider'))
    native_dependencies = helper_target(project, provider, 'ReactNativeDependencies')
    require!(dependency.isa == 'PBXAggregateTarget' && provider.isa == 'PBXAggregateTarget' &&
             native_dependencies.isa == 'PBXAggregateTarget' &&
             dependency.dependencies.map(&:target) == [provider] &&
             provider.dependencies.map(&:target) == [native_dependencies],
             'Original React prebuilt helper chain changed')
    phases = provider.shell_script_build_phases.select { |phase| phase.name == '[CP] Copy XCFrameworks' }
    expected = '"${PODS_ROOT}/Target Support Files/React-Core-prebuilt/React-Core-prebuilt-xcframeworks.sh"'
    require!(phases.length == 1 && phases.first.shell_script.strip == expected,
             'Original React helper copy phase is missing or changed')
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
      dependencies = rule.fetch('buildDependencies', [])
      headers = rule.fetch('headerSearchPaths', [])
      projection = if dependencies.include?('React-Core') && headers.include?('$(PODS_ROOT)/Headers/Public/React-Core')
        react_prebuilt_header_projection(root, manifest)
      end
      { 'target' => rule.fetch('podTarget'), 'source' => source.to_s, 'output' => output.to_s,
        'inputSHA256' => digest(raw), 'outputSHA256' => rule.fetch('outputSHA256'),
        'dependencies' => dependencies, 'headerSearchPaths' => headers,
        'frameworkSearchPaths' => projection ? [projection.fetch('frameworkSearchPath')] : [],
        'helperProjection' => projection, 'content' => transform(raw, rule) }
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
      entry.fetch('dependencies').each do |name|
        dependency = helper_target(project, target, name)
        verify_helper_projection!(project, dependency, entry.fetch('helperProjection'))
      end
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
        dependency = helper_target(project, target, name)
        target.add_dependency(dependency) unless target.dependencies.any? { |item| item.target == dependency }
      end
      { 'HEADER_SEARCH_PATHS' => 'headerSearchPaths', 'FRAMEWORK_SEARCH_PATHS' => 'frameworkSearchPaths' }.each do |setting, key|
        next if entry.fetch(key).empty?
        target.build_configurations.each do |configuration|
          previous = Array(configuration.build_settings[setting])
          configuration.build_settings[setting] = (previous + ['$(inherited)'] + entry.fetch(key)).uniq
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
        dependency = helper_target(installer.pods_project, target, name)
        verify_helper_projection!(installer.pods_project, dependency, entry.fetch('helperProjection'))
        require!(target.dependencies.any? { |item| item.target == dependency },
                 'Original helper product dependency is missing')
      end
      target.build_configurations.each do |configuration|
        { 'HEADER_SEARCH_PATHS' => 'headerSearchPaths', 'FRAMEWORK_SEARCH_PATHS' => 'frameworkSearchPaths' }.each do |setting, key|
          actual = Array(configuration.build_settings[setting])
          require!((entry.fetch(key) - actual).empty?, "Original helper #{setting} is missing")
        end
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
