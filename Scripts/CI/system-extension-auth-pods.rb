# Separate compiler ownership for the original Google sign-in wrapper.
# The full original app implementation stays in the Application Pod variant.
# Only the system variant rejects presentation APIs that Apple's SDK forbids.
require_relative 'system-extension-native-sources'

module MaktabahSystemAuthPods
  NAME = 'RNGoogleSignin'.freeze
  MARKER = 'RNGoogleSignin/SystemExtension'.freeze
  MANIFEST = 'Vendor/SefariaMobile/Integration/Patches/native-extension-auth-v1.json'.freeze
  OUTPUT = 'build/system-native-auth-pods/RNGoogleSignin'.freeze
  OVERLAY = 'Pods/MaktabahSystemSources/auth/RNGoogleSignin.mm'.freeze
  RECEIPT = 'Pods/MaktabahSystemSources/auth/receipt.json'.freeze
  PHASE = '[Maktabah] Verify Original Auth Ownership'.freeze
  Native = MaktabahSystemNativeSources

  module_function

  def package_path(root)
    Pathname.new(root).realpath.join(OUTPUT)
  end

  def admission(root)
    root = Pathname.new(root).realpath
    raw = Native.bytes(root.join(MANIFEST))
    manifest = JSON.parse(raw)
    Native.require!(manifest.fetch('schema') == 'maktabah.native-extension-auth/1',
                    'Unknown original auth ownership schema')
    upstream = root.join('Vendor/SefariaMobile/Upstream')
    Native.require!(Native.digest(Native.bytes(upstream.join('package-lock.json'))) ==
                    manifest.fetch('packageLockSHA256'), 'Original dependency lock changed')
    package = upstream.join('node_modules',
      Native.relative_path(manifest.fetch('packagePath'))).realpath
    package_raw = Native.bytes(package.join('package.json'))
    metadata = JSON.parse(package_raw)
    Native.require!(metadata.fetch('name') == manifest.fetch('packageName') &&
                    metadata.fetch('version') == manifest.fetch('version') &&
                    Native.digest(package_raw) == manifest.fetch('packageSHA256'),
                    'Original Google sign-in package changed')
    original_ios = package.join('ios')
    Native.require!(original_ios.directory? && !original_ios.symlink?,
                    'Original Google sign-in source owner changed')
    paths = Dir.glob(original_ios.join('**/*').to_s).select { |path| File.file?(path) }.sort
    actual_files = paths.to_h do |path|
      [Pathname.new(path).relative_path_from(package).to_s, Native.digest(Native.bytes(path))]
    end
    Native.require!(actual_files == manifest.fetch('originalIOSFiles'),
                    'Original Google sign-in iOS source tree changed')
    autolinker = upstream.join('node_modules/react-native/scripts/cocoapods/autolinking.rb')
    Native.require!(Native.digest(Native.bytes(autolinker)) == manifest.fetch('autolinkingSHA256'),
                    'Original manual-dependency autolinking contract changed')
    podspec = Native.transform(Native.bytes(package.join('RNGoogleSignin.podspec')),
                               manifest.fetch('podspec'))
    source = package.join('ios/RNGoogleSignin.mm')
    overlay = Native.transform(Native.bytes(source), manifest.fetch('source'))
    { 'root' => root, 'manifestSHA256' => Native.digest(raw), 'package' => package,
      'packageRaw' => package_raw, 'originalIOSFiles' => actual_files,
      'podspec' => podspec, 'source' => source.to_s, 'overlay' => overlay,
      'output' => root.join(OVERLAY).to_s }
  end

  def prepare!(root)
    data = admission(root)
    output = package_path(data.fetch('root'))
    Native.owned_directory(data.fetch('root'), output)
    Native.write_owned_file(output.join('package.json'), data.fetch('packageRaw'))
    Native.write_owned_file(output.join('RNGoogleSignin.podspec'), data.fetch('podspec'))
    # CocoaPods FileAccessor excludes directory symlinks. Materialize the small,
    # fully pinned source tree, then bind compiler entries back to originals.
    source = data.fetch('package').join('ios')
    previous_link = output.join('ios')
    if previous_link.symlink?
      Native.require!(previous_link.realpath == source, 'Generated auth source link changed owner')
      File.unlink(previous_link)
    end
    data.fetch('originalIOSFiles').each_key do |relative|
      destination = output.join(Native.relative_path(relative))
      Native.owned_directory(data.fetch('root'), destination.dirname)
      Native.write_owned_file(destination, Native.bytes(data.fetch('package').join(relative)))
    end
    output.to_s
  end

  def native_target(installer, pod)
    matches = installer.pods_project.native_targets.select { |target| target.name == pod.label }
    Native.require!(matches.length == 1, 'Missing or ambiguous original auth compiler target')
    matches.first
  end

  def roles(installer)
    pods = installer.pod_targets.select { |target| target.root_spec.name == NAME }
    Native.require!(pods.length == 2, 'Auth application and extension products were deduplicated')
    systems, applications = pods.partition { |target| target.specs.any? { |spec| spec.name == MARKER } }
    Native.require!(systems.length == 1 && applications.length == 1,
                    'Auth compilation ownership is missing or ambiguous')
    application = applications.first
    system = systems.first
    Native.require!(native_target(installer, application) != native_target(installer, system),
                    'Auth application and extension share a compiler target')
    { 'application' => application, 'systemExtension' => system }
  end

  def original_build_file(target, data)
    Native.source_build_file(target, 'source' => data.fetch('source'), 'output' => data.fetch('output'),
                             'target' => target.name)
  end

  def target_configuration(target, configuration)
    reference = configuration.base_configuration_reference
    Native.require!(reference && reference.real_path.file?, 'Missing original auth compiler configuration')
    raw = reference.real_path.read
    inline = configuration.build_settings
    api_only = inline.fetch('APPLICATION_EXTENSION_API_ONLY') do
      raw[/^APPLICATION_EXTENSION_API_ONLY = (.+)$/, 1]
    end
    definitions = Array(inline['GCC_PREPROCESSOR_DEFINITIONS']).join(' ') + ' ' +
                  raw[/^GCC_PREPROCESSOR_DEFINITIONS = (.+)$/, 1].to_s
    [api_only, definitions.include?('MAKTABAH_SYSTEM_AUTH_EXTENSION=1')]
  end

  def check_graph!(installer, data, require_overlay:)
    owners = roles(installer)
    app = installer.aggregate_targets.find { |item| item.target_definition.name == 'Maktabah-iOS' }
    Native.require!(app, 'Missing original application Pods aggregate')
    Native.require!(app.pod_targets.select { |item| item.root_spec.name == NAME } ==
                    [owners.fetch('application')], 'Application lost its original auth product')
    definitions = JSON.parse(Native.bytes(data.fetch('root').join(
      'Source/ChavrusaText/SystemIntegration/Targets/targets.json'))).fetch('targets')
    definitions.each do |definition|
      aggregate = installer.aggregate_targets.find do |item|
        item.target_definition.name == definition.fetch('name')
      end
      Native.require!(aggregate && aggregate.pod_targets.select { |item| item.root_spec.name == NAME } ==
                      [owners.fetch('systemExtension')], 'System host has the wrong original auth product')
    end
    records = owners.map do |role, pod|
      native = native_target(installer, pod)
      Native.require!(native && native.product_reference, 'Missing original auth native product')
      paths = native.source_build_phase.files.map { |item| item.file_ref&.real_path&.expand_path&.to_s }.compact
      data.fetch('originalIOSFiles').each_key do |relative|
        next unless ['.m', '.mm'].include?(File.extname(relative))
        expected = data.fetch('package').join(relative).to_s
        if role == 'systemExtension' && require_overlay && relative == 'ios/RNGoogleSignin.mm'
          expected = data.fetch('output')
        end
        Native.require!(paths.count(expected) == 1, 'Original auth compiler source closure is incomplete')
      end
      native.build_configurations.each do |configuration|
        api_only, marker = target_configuration(native, configuration)
        if role == 'systemExtension'
          Native.require!(api_only == 'YES' && marker, 'System auth variant lost extension API checking')
        else
          Native.require!(api_only != 'YES' && !marker, 'Application auth compilation was changed to extension mode')
        end
      end
      source_file = original_build_file(native, data)
      path = source_file.file_ref.real_path.expand_path
      if role == 'application'
        Native.require!(path.realpath.to_s == data.fetch('source'),
                        'Application auth source is not the original dependency')
      elsif require_overlay
        Native.require!(path.to_s == data.fetch('output'),
                        'System auth source is not the verified presentation rejection overlay')
      end
      { 'role' => role, 'target' => native.name, 'product' => native.product_reference.path,
        'specs' => pod.specs.map(&:name).sort,
        'source' => role == 'application' ? data.fetch('source') : data.fetch('output') }
    end
    Native.require!(records.map { |item| item.fetch('product') }.uniq.length == 2,
                    'Auth variants share one native library product')
    records
  end

  def bind_original_sources!(installer, data)
    project = installer.pods_project
    generated = package_path(data.fetch('root'))
    group = project.main_group.groups.find { |item| item.display_name == 'Maktabah System Native Sources' } ||
            project.main_group.new_group('Maktabah System Native Sources')
    roles(installer).values.each do |pod|
      native_target(installer, pod).source_build_phase.files.each do |build_file|
        path = build_file.file_ref&.real_path&.expand_path
        next unless path && path.to_s.start_with?(generated.to_s + '/')
        relative = path.relative_path_from(generated).to_s
        expected = data.fetch('originalIOSFiles').fetch(relative)
        original = data.fetch('package').join(relative)
        Native.require!(Native.digest(Native.bytes(path)) == expected &&
                        Native.digest(Native.bytes(original)) == expected,
                        'Original auth compiler source copy changed')
        reference = group.files.find { |item| item.path == original.to_s }
        unless reference
          reference = project.new(Xcodeproj::Project::Object::PBXFileReference)
          reference.path = original.to_s
          reference.source_tree = '<absolute>'
          reference.last_known_file_type = { '.m' => 'sourcecode.c.objc',
            '.mm' => 'sourcecode.cpp.objcpp' }.fetch(original.extname)
          group.children << reference
        end
        build_file.file_ref = reference
      end
    end
  end

  def receipt(data, records)
    { 'schema' => 'maktabah.native-extension-auth-receipt/1',
      'sourceSHA' => Native.source_sha(data.fetch('root')), 'manifestSHA256' => data.fetch('manifestSHA256'),
      'generatorSHA256' => Native.digest(Native.bytes(__FILE__)),
      'originalIOSFiles' => data.fetch('originalIOSFiles'), 'bindings' => records,
      'podspecSHA256' => Native.digest(data.fetch('podspec')),
      'overlaySHA256' => Native.digest(data.fetch('overlay')),
      'applicationSourceUnchanged' => true, 'originalDependencyEdited' => false,
      'extensionAPIChecksDisabled' => false, 'nativeRuntimeExecuted' => false }
  end

  def install!(installer, root)
    data = admission(root)
    bind_original_sources!(installer, data)
    check_graph!(installer, data, require_overlay: false)
    owners = roles(installer)
    system = native_target(installer, owners.fetch('systemExtension'))
    output = Pathname.new(data.fetch('output'))
    Native.owned_directory(data.fetch('root').join('Pods'), output.dirname)
    Native.write_owned_file(output, data.fetch('overlay'))
    project = installer.pods_project
    group = project.main_group.groups.find { |item| item.display_name == 'Maktabah System Native Sources' } ||
            project.main_group.new_group('Maktabah System Native Sources')
    relative = output.relative_path_from(project.path.dirname).to_s
    reference = group.files.find { |item| item.path == relative }
    unless reference
      reference = project.new(Xcodeproj::Project::Object::PBXFileReference)
      reference.path = relative
      reference.source_tree = 'SOURCE_ROOT'
      reference.last_known_file_type = 'sourcecode.cpp.objcpp'
      group.children << reference
    end
    original_build_file(system, data).file_ref = reference
    owners.values.each do |pod|
      target = native_target(installer, pod)
      phase = target.shell_script_build_phases.find { |item| item.name == PHASE } ||
              target.new_shell_script_build_phase(PHASE)
      phase.shell_path = '/bin/sh'
      phase.shell_script = 'set -eu' + "\n" +
        '/usr/bin/ruby "$PODS_ROOT/../Scripts/CI/system-extension-auth-pods.rb" --verify "$PODS_ROOT/.."' + "\n"
      phase.show_env_vars_in_log = '0'
      phase.always_out_of_date = '1'
      target.build_phases.delete(phase)
      target.build_phases.insert(0, phase)
    end
    records = check_graph!(installer, data, require_overlay: true)
    Native.write_owned_file(data.fetch('root').join(RECEIPT), (JSON.pretty_generate(receipt(data, records)) + "\n").b)
    verify_project!(installer, root)
  end

  def verify!(root)
    data = admission(root)
    output = package_path(data.fetch('root'))
    Native.require!(Native.bytes(output.join('package.json')) == data.fetch('packageRaw') &&
                    Native.bytes(output.join('RNGoogleSignin.podspec')) == data.fetch('podspec') &&
                    output.join('ios').directory? && !output.join('ios').symlink?,
                    'Generated original auth package ownership changed')
    generated_files = Dir.glob(output.join('ios/**/*').to_s).select { |path| File.file?(path) }.sort.to_h do |path|
      [Pathname.new(path).relative_path_from(output).to_s, Native.digest(Native.bytes(path))]
    end
    Native.require!(generated_files == data.fetch('originalIOSFiles'),
                    'Generated original auth source/header copies changed')
    Native.require!(Native.bytes(data.fetch('output')) == data.fetch('overlay'),
                    'Generated original auth compiler input changed')
    report = JSON.parse(Native.bytes(data.fetch('root').join(RECEIPT)))
    records = report.fetch('bindings')
    Native.require!(records.is_a?(Array) && records.map { |item| item.fetch('role') }.sort ==
                    %w[application systemExtension] &&
                    records.map { |item| item.fetch('target') }.uniq.length == 2 &&
                    records.map { |item| item.fetch('product') }.uniq.length == 2,
                    'Auth product ownership receipt is invalid')
    records.each do |item|
      expected = item.fetch('role') == 'application' ? data.fetch('source') : data.fetch('output')
      Native.require!(item.fetch('source') == expected, 'Auth source ownership receipt changed')
    end
    Native.require!(report == receipt(data, records), 'Auth source or receipt binding changed')
    if ENV['TARGET_NAME']
      record = records.find { |item| item.fetch('target') == ENV['TARGET_NAME'] }
      Native.require!(record, 'Auth compilation has an unverified target owner')
      expected_extension = record.fetch('role') == 'systemExtension'
      Native.require!((ENV['APPLICATION_EXTENSION_API_ONLY'] == 'YES') == expected_extension,
                      'Auth compilation host mode disagrees with its product')
    end
    [data, records]
  end

  def verify_project!(installer, root)
    data, records = verify!(root)
    Native.require!(check_graph!(installer, data, require_overlay: true) == records,
                    'Generated original auth graph changed after admission')
    roles(installer).values.each do |pod|
      Native.require!(native_target(installer, pod).shell_script_build_phases.count { |phase| phase.name == PHASE } == 1,
                      'Original auth verification phase is missing or duplicated')
    end
    true
  end
end

if $PROGRAM_NAME == __FILE__
  abort 'Usage: system-extension-auth-pods.rb --verify PROJECT_ROOT' unless ARGV.length == 2 && ARGV[0] == '--verify'
  MaktabahSystemAuthPods.verify!(ARGV[1])
  puts 'Original application auth and separate extension presentation policy verified.'
end
