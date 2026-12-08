# Runs the actual installed CocoaPods/Xcodeproj/Expo generators; no native build.
require 'fileutils'
require 'json'
require 'open3'
require 'pathname'
require_relative '../../../Scripts/CI/original-expo-pod-projection'

root = Pathname.new(ARGV.fetch(0)).realpath
out = Pathname.new(ARGV.fetch(1)).expand_path
raise 'Preserve previous controls' if out.exist?
out.mkpath
checks = []
check = ->(name, &block) { raise name unless block.call; checks << name }
deny = lambda do |name, fragment, &block|
  begin
    block.call
  rescue => error
    raise "#{name}: #{error}" unless error.message.include?(fragment)
    checks << name
  else
    raise "#{name}: malformed graph was admitted"
  end
end
m = MaktabahOriginalExpoPodProjection
sandbox = Pod::Sandbox.new(out.join('Pods'))
sandbox.prepare
project = Pod::Project.new(out.join('Pods/Pods.xcodeproj'))
platform = Pod::Platform.new(:ios, '27.0')
configurations = { 'Debug' => :debug, 'Release' => :release }
podfile = Pod::Podfile.new do
  self.platform :ios, '27.0'
  target 'Maktabah-iOS' do
    self.project 'Maktabah.xcodeproj'
  end
end
definition = podfile.target_definitions.fetch('Maktabah-iOS')
project.build_configurations.find { |c| c.name == 'Debug' }.build_settings[m::DEFINITIONS] =
  ['$(inherited)', 'DEBUG=1', 'COCOAPODS=1']
project.build_configurations.find { |c| c.name == 'Release' }.build_settings[m::DEFINITIONS] =
  ['$(inherited)', 'COCOAPODS=1', 'RELEASE_NATIVE=1']
pods = m::EXPO_BINARY_PODS.map do |name|
  directory = out.join('Pods', name)
  directory.mkpath
  directory.join("#{name}.xcframework").mkpath
  directory.join('Public.h').write("/* original header fixture */\n")
  spec = Pod::Spec.new do |s|
    s.name = name
    s.version = '58.0.0'
    s.summary = 'Original generator control fixture'
    s.source = { :http => 'file:///fixture.tar.gz' }
    s.source_files = 'Public.h'
    s.vendored_frameworks = "#{name}.xcframework"
  end
  accessor = Pod::Sandbox::FileAccessor.new(directory, spec.consumer(:ios))
  pod = Pod::PodTarget.new(sandbox, Pod::BuildType.static_library, configurations, [], platform,
                          [spec], [definition], [accessor])
  target = project.new_target(:static_library, pod.label, :ios, '27.0')
  dummy = directory.join("#{pod.label}-dummy.m")
  dummy.write(Pod::Generator::DummySource.new(pod.label).generate)
  target.add_file_references([project.main_group.new_file(dummy.to_s)])
  target.build_configurations.each do |configuration|
    configuration.build_settings[m::DEFINITIONS] = ['$(inherited)', 'PRESERVED_TARGET=1']
  end
  pod
end
source_target = project.new_target(:static_library, 'UnrelatedSourcePod', :ios, '27.0')
app = project.new_target(:application, 'Maktabah-iOS', :ios, '27.0')
test_target = project.new_target(:unit_test_bundle, 'Maktabah-iOSNativeTests', :ios, '27.0')
before = [source_target, app, test_target].to_h { |t| [t.uuid, Marshal.load(Marshal.dump(t.to_hash))] }
installer = Struct.new(:pod_targets, :pods_project).new(pods, project)
original_mapping = Marshal.load(Marshal.dump(configurations))
check.call('original project Debug inheritance reproduces DEBUG=1') {
  m.resolved_definitions(project.native_targets.find { |t| t.name == pods.first.label }, 'Debug').include?('DEBUG=1')
}
records = m.install_release_flavor!(installer)
check.call('five actual binary wrappers select Release including original static Asset') {
  records.size == 5 && records.all? { |row| row.fetch('afterDefinitions').values.all? { |v|
    v.include?('RELEASE_NATIVE=1') && v.include?('PRESERVED_TARGET=1') && !v.include?('DEBUG=1') } }
}
check.call('shared CocoaPods configuration mapping untouched') { configurations == original_mapping }
without_brownfield = Struct.new(:pod_targets, :pods_project).new(
  pods.reject { |pod| pod.pod_name == 'ExpoBrownfield' }, project)
check.call('SDK-only Brownfield does not add an unneeded CocoaPods target') {
  m.install_release_flavor!(without_brownfield).map { |row| row.fetch('pod') }.sort ==
    (m::REQUIRED_EXPO_BINARY_PODS + ['ExpoAsset']).sort
}
without_optional = Struct.new(:pod_targets, :pods_project).new(
  pods.select { |pod| m::REQUIRED_EXPO_BINARY_PODS.include?(pod.pod_name) }, project)
check.call('historical required original binary selection remains unchanged') {
  m.install_release_flavor!(without_optional).map { |row| row.fetch('pod') }.sort ==
    m::REQUIRED_EXPO_BINARY_PODS.sort
}

check.call('application native tests and source Pod remain byte-identical Debug') {
  [source_target, app, test_target].all? { |t| t.to_hash == before.fetch(t.uuid) &&
    m.resolved_definitions(t, 'Debug').include?('DEBUG=1') }
}
first = project.native_targets.find { |t| t.name == pods.first.label }
bad_source = out.join('UnreviewedImplementation.swift')
bad_source.write('struct UnreviewedImplementation {}')
bad_ref = project.main_group.new_file(bad_source.to_s)
first.add_file_references([bad_ref])
deny.call('reject unexpected compiled implementation', 'Unexpected compiled implementation') {
  m.install_release_flavor!(installer)
}
first.source_build_phase.files.find { |f| f.file_ref == bad_ref }.remove_from_project

expo = root.join('Vendor/SefariaMobile/Upstream/node_modules/expo-modules-autolinking/scripts/ios/precompiled_modules.rb')
require expo.to_s
react = out.join('react/scripts/xcode')
react.mkpath
react.join('with-environment.sh').write("export NODE_BINARY=/bin/bash\n")
recorder = out.join('record-config.sh')
recorder.write('printf "%s\n" "$@" > "$RECORDED_ARGS"' + "\n")
switch = Expo::PrecompiledModules.send(:xcframework_switch_script, 'ExpoModulesCore',
  out.join('MissingArtifacts').to_s, recorder.to_s)
script = out.join('original-expo-switch.sh')
script.write(switch)
[['before', ['DEBUG=1']], ['after', m.resolved_definitions(first, 'Debug')]].each do |label, defs|
  args = out.join("selector-#{label}.txt")
  _, stderr, status = Open3.capture3({ 'GCC_PREPROCESSOR_DEFINITIONS' => defs.join(' '),
    'REACT_NATIVE_PATH' => out.join('react').to_s, 'RECORDED_ARGS' => args.to_s }, '/bin/sh', script.to_s)
  raise stderr unless status.success?
  check.call("actual original Expo switch selects #{label == 'before' ? 'debug' : 'release'}") {
    args.read.lines.map(&:strip).each_cons(2).any? { |a,b| a == '-c' && b == (label == 'before' ? 'debug' : 'release') }
  }
end

aggregate = Pod::AggregateTarget.new(sandbox, Pod::BuildType.static_library, configurations, [], platform,
  definition, out, project, [app.uuid], configurations.to_h { |name,_| [name, pods] })
frameworks = ((m::SDK_DYNAMIC_FRAMEWORKS - ['ExpoBrownfield']) + ['OtherOriginalFramework']).map do |name|
  Pod::Xcode::FrameworkPaths.new(Pathname.new('$' + "{PODS_XCFRAMEWORKS_BUILD_DIR}/#{name}/#{name}.framework"))
end
maps = configurations.to_h { |name,_| [name, frameworks.dup] }
aggregate.instance_variable_set(:@framework_paths_by_config, maps)
aggregate.instance_variable_set(:@xcframeworks_by_config, configurations.to_h { |name,_| [name, []] })
before_maps = maps.transform_values(&:dup)
proof = { 'ownerTarget' => 'Maktabah-iOS', 'frameworks' => m::SDK_DYNAMIC_FRAMEWORKS.dup,
  'actualNativeConfiguration' => 'Release', 'sdkAdmissionSHA256' => 'a' * 64,
  'normalizedCatalogSHA256' => 'b' * 64, 'wholeNormalizedInventoryEqual' => true }
m.register_embed_owner!(aggregate, proof)
m.install_original_generator_hooks!
original_generator = Pod::Generator::EmbedFrameworksScript.new(maps, aggregate.xcframeworks_by_config).generate
generator = Pod::Installer::Xcode::PodsProjectGenerator::AggregateTargetInstaller.new(sandbox, project, aggregate)
generator.send(:create_support_files_dir)
generator.send(:create_support_files_group)
generator.send(:create_embed_frameworks_script)
generated = aggregate.embed_frameworks_script_path.read
check.call('original embed generator retains other framework and removes only SDK copy ownership') {
  generated.include?('install_framework "' + '$' + '{PODS_XCFRAMEWORKS_BUILD_DIR}/OtherOriginalFramework/') &&
    m::SDK_DYNAMIC_FRAMEWORKS.none? { |name| generated.include?("install_framework \"#{'$'}{PODS_XCFRAMEWORKS_BUILD_DIR}/#{name}/") } &&
    original_generator.include?('install_framework "' + '$' + '{PODS_XCFRAMEWORKS_BUILD_DIR}/ExpoModulesCore/')
}
integrator = Pod::Installer::UserProjectIntegrator::TargetIntegrator.new(aggregate)
integrator.send(:add_embed_frameworks_script_phase)
phase = app.shell_script_build_phases.find { |p| p.name == '[CP] Embed Pods Frameworks' }
lists = configurations.keys.flat_map { |c| [
  aggregate.embed_frameworks_script_input_files_path(c), aggregate.embed_frameworks_script_output_files_path(c)
] }
actual_io = if phase && !Array(phase.input_file_list_paths).empty?
  lists.map { |path| path.read }
else
  [Array(phase&.input_paths).join("\n"), Array(phase&.output_paths).join("\n")]
end
check.call('original input/output generator uses identical embedding projection') {
  phase && actual_io.all? { |value| value.include?('OtherOriginalFramework.framework') &&
    m::SDK_DYNAMIC_FRAMEWORKS.none? { |name| value.include?("/#{name}.framework") } }
}
check.call('original link maps and generator target identities retained') {
  aggregate.framework_paths_by_config == before_maps && generator.target.equal?(aggregate) &&
    integrator.target.equal?(aggregate)
}
bad = proof.merge('frameworks' => proof.fetch('frameworks') - ['ExpoModulesJSI'])
deny.call('reject incomplete seven-framework delegation', 'Incomplete original SDK') {
  m.register_embed_owner!(aggregate, bad)
}
bad = proof.merge('wholeNormalizedInventoryEqual' => false)
deny.call('reject unverified same-byte owner assertion', 'Actual admitted SDK/catalog equality') {
  m.register_embed_owner!(aggregate, bad)
}
# Read the failed real installation's generated project without saving it.
# These Pod metadata fixtures describe only the actual source-free vendored
# paths; native/SDK admission remains the separate original whole-byte proof.
actual_path = root.join('Pods/Pods.xcodeproj')
actual_project_bytes = Digest::SHA256.file(actual_path.join('project.pbxproj')).hexdigest
actual = Xcodeproj::Project.open(actual_path)
actual_sandbox = Pod::Sandbox.new(root.join('Pods'))
actual_names = %w[ExpoAsset ExpoModulesCore ExpoModulesJSI ExpoModulesWorklets]
actual_pods = actual_names.map do |name|
  directory = actual_sandbox.pod_dir(name)
  relative = name == 'ExpoModulesJSI' ? "Products/#{name}.xcframework" : "#{name}.xcframework"
  raise "Missing actual vendored input #{name}" unless directory.join(relative, 'Info.plist').file?
  original = Pod::Specification.from_file(actual_sandbox.specification_path(name))
  spec = Pod::Spec.new do |value|
    value.name = original.name
    value.version = original.version
    value.summary = 'Projection control using the actual installed vendored tree'
    value.source = original.source
    value.vendored_frameworks = relative
  end
  accessor = Pod::Sandbox::FileAccessor.new(directory, spec.consumer(:ios))
  Pod::PodTarget.new(actual_sandbox, Pod::BuildType.static_library, configurations, [], platform,
                    [spec], [definition], [accessor])
end
actual_installer = Struct.new(:pod_targets, :pods_project).new(actual_pods, actual)
actual_targets = actual.targets.select { |target| actual_names.include?(target.name) }
check.call('actual four source-free vendored Pods are original aggregate targets') {
  actual_targets.size == 4 && actual_targets.all? { |target| target.isa == 'PBXAggregateTarget' } &&
    actual_pods.none?(&:should_build?)
}
structure = ->(target) {
  { 'target' => target.to_hash,
    'phases' => target.build_phases.map(&:to_hash),
    'dependencies' => target.dependencies.map(&:to_hash) }
}
actual_before = actual.targets.to_h { |target| [target.uuid, Marshal.load(Marshal.dump(structure.call(target)))] }
actual_configs = actual.targets.to_h { |target| [target.uuid, Marshal.load(Marshal.dump(
  target.build_configurations.to_h { |configuration| [configuration.uuid, configuration.to_hash] }))] }
project_configs = Marshal.load(Marshal.dump(actual.build_configurations.map(&:to_hash)))
actual_records = m.install_release_flavor!(actual_installer)
check.call('actual aggregates select their unchanged original Release definitions') {
  actual_records.size == 4 && actual_records.all? { |record|
    record.fetch('afterDefinitions').values.all? { |value|
      value == record.fetch('beforeDefinitions').fetch('Release') &&
        value.include?('POD_CONFIGURATION_RELEASE=1') &&
        value.none? { |item| item.match?(/\ADEBUG(?:=|\z)/) }
    }
  }
}
check.call('actual script phases dependencies and target structures stay identical') {
  actual.targets.all? { |target| structure.call(target) == actual_before.fetch(target.uuid) }
}
check.call('actual unrelated target and project configurations stay identical') {
  actual.build_configurations.map(&:to_hash) == project_configs &&
    actual.targets.reject { |target| actual_names.include?(target.name) }.all? { |target|
      target.build_configurations.to_h { |configuration| [configuration.uuid, configuration.to_hash] } ==
        actual_configs.fetch(target.uuid)
    }
}
first_pod = actual_pods.first
first_pod.define_singleton_method(:should_build?) { true }
deny.call('reject compilable aggregate binary wrapper', 'Compiled implementation cannot use an aggregate') {
  m.install_release_flavor!(actual_installer)
}
first_pod.singleton_class.remove_method(:should_build?)
first_actual = actual_targets.find { |target| target.name == first_pod.label }
unexpected_phase = actual.new(Xcodeproj::Project::Object::PBXSourcesBuildPhase)
# Xcodeproj itself rejects adding Sources to an aggregate. Inject the malformed
# reader result only in memory to exercise our guard independently as well.
deny.call('original Xcodeproj rejects an aggregate Sources phase', 'Type checking error') {
  first_actual.build_phases << unexpected_phase
}
original_phases = first_actual.build_phases.to_a
first_actual.define_singleton_method(:build_phases) { original_phases + [unexpected_phase] }
deny.call('reject Sources phase on source-free aggregate', 'Compiled implementation cannot use an aggregate') {
  m.install_release_flavor!(actual_installer)
}
first_actual.singleton_class.remove_method(:build_phases)
unexpected_phase.remove_from_project
check.call('actual failed project bytes remain unchanged on disk') {
  Digest::SHA256.file(actual_path.join('project.pbxproj')).hexdigest == actual_project_bytes
}

report = { 'schema' => 'otzaria.original-expo-pod-generator-controls/1',
  'status' => 'PASS', 'checks' => checks, 'count' => checks.size,
  'cocoapods' => Pod::VERSION, 'xcodeproj' => Xcodeproj::VERSION,
  'expoGeneratorSHA256' => Digest::SHA256.file(expo).hexdigest,
  'projectionSHA256' => Digest::SHA256.file(Pathname.new(__dir__).join('../../../Scripts/CI/original-expo-pod-projection.rb')).hexdigest,
  'actualProjectSHA256' => actual_project_bytes, 'actualProjection' => actual_records,
  'nativeCompile' => false, 'sdkAdmission' => false, 'consumerChanged' => false }
project.save
out.join('RESULT.json').write(JSON.pretty_generate(report) + "\n")
puts JSON.generate(report)
