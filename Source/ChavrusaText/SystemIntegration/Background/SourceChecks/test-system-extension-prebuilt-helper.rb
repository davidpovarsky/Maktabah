#!/usr/bin/env ruby
# Real CocoaPods/Xcodeproj graph controls with unchanged copied native inputs.
# This does not compile an application or qualify native/runtime behavior.
require 'cocoapods'
require 'json'
require 'pathname'

root = Pathname.new(ARGV.fetch(0)).realpath
marker = JSON.parse(root.join('TEST-PROJECTION.json').read)
raise 'This runner requires an owned, copied test projection' unless
  marker.fetch('disposableTestProjection') == true && marker.fetch('path') == root.to_s
helper = ARGV[1] || File.expand_path('../../../../../Scripts/CI/system-extension-native-sources.rb', __dir__)
require helper
manifest = JSON.parse(root.join(MaktabahSystemNativeSources::MANIFEST).read)
specs = manifest.fetch('packages').select { |_, entry| entry.fetch('origin') == 'cocoapods' }.keys.map do |name|
  Struct.new(:root_spec).new(Pod::Specification.from_file(root.join('Pods/Local Podspecs', "#{name}.podspec.json")))
end
make_installer = lambda do
  Struct.new(:pods_project, :pod_targets).new(Xcodeproj::Project.open(root.join('Pods/Pods.xcodeproj')), specs)
end
installer = make_installer.call
if ARGV[2] == '--baseline'
  begin
    MaktabahSystemNativeSources.install!(installer, root)
  rescue RuntimeError => error
    raise unless error.message == 'Missing original helper product: React-Core'
    puts JSON.pretty_generate(status: 'ORIGINAL_FAILURE_REPRODUCED', error: error.message,
      originalNativeInputs: true, nativeRuntimeExecuted: false)
    exit 0
  end
  raise 'The original prebuilt React helper failure was not reproduced'
end

checks = []
check = lambda do |name, value|
  raise name unless value
  checks << name
end
legacy_project = make_installer.call.pods_project
legacy_project.targets.find { |item| item.name == 'React-Core' }.remove_from_project
legacy_target = legacy_project.native_targets.find { |item| item.name == 'AppAuth' }
legacy_target.name = 'React-Core'
legacy_consumer = legacy_project.native_targets.find { |item| item.name == 'GoogleSignIn' }
check.call('Actual native compiler target remains a supported helper representation',
  MaktabahSystemNativeSources.helper_target(legacy_project, legacy_consumer, 'React-Core') == legacy_target)
MaktabahSystemNativeSources.verify_helper_projection!(legacy_project, legacy_target, nil)
app_auth = installer.pods_project.native_targets.find { |target| target.name == 'AppAuth' }
app_auth.build_configurations.each do |configuration|
  configuration.build_settings['HEADER_SEARCH_PATHS'] = ['$(inherited)', '$(PODS_ROOT)/ExistingOriginalHeaders']
  configuration.build_settings['FRAMEWORK_SEARCH_PATHS'] = ['$(inherited)', '$(PODS_ROOT)/ExistingOriginalFrameworks']
end
MaktabahSystemNativeSources.install!(installer, root)
check.call('Original install and full graph verification', MaktabahSystemNativeSources.verify_project!(installer, root))
MaktabahSystemNativeSources.install!(installer, root)
check.call('Repeated install preserves one dependency and one verifier phase',
  %w[AppAuth GoogleSignIn].all? do |name|
    target = installer.pods_project.native_targets.find { |item| item.name == name }
    target.dependencies.count { |item| item.target&.name == 'React-Core' } == 1 &&
      target.shell_script_build_phases.count { |phase| phase.name == MaktabahSystemNativeSources::PHASE } == 1
  end)
check.call('Declared, effective and pre-existing paths remain in both configurations',
  app_auth.build_configurations.all? do |configuration|
    headers = configuration.build_settings['HEADER_SEARCH_PATHS']
    frameworks = configuration.build_settings['FRAMEWORK_SEARCH_PATHS']
    headers.include?('$(PODS_ROOT)/Headers/Public/React-Core') &&
      headers.include?('$(PODS_ROOT)/ExistingOriginalHeaders') &&
      frameworks.include?('$(PODS_XCFRAMEWORKS_BUILD_DIR)/React-Core-prebuilt') &&
      frameworks.include?('$(PODS_ROOT)/ExistingOriginalFrameworks') &&
      frameworks.include?('$(inherited)')
  end)
installer.pods_project.save
reopened = make_installer.call
check.call('Saved real Pods graph reopens and verifies', MaktabahSystemNativeSources.verify_project!(reopened, root))
report = JSON.parse(root.join(MaktabahSystemNativeSources::OUTPUT, 'receipt.json').read)
projected = report.fetch('files').select { |entry| entry['helperProjection'] }
check.call('Both original consumers retain their declarations and both original slice proofs',
  projected.map { |entry| entry['target'] }.sort == %w[AppAuth GoogleSignIn] &&
  projected.all? { |entry| entry['helperProjection']['headers'].length == 2 &&
    entry['headerSearchPaths'] == ['$(PODS_ROOT)/Headers/Public/React-Core'] &&
    entry['frameworkSearchPaths'] == ['$(PODS_XCFRAMEWORKS_BUILD_DIR)/React-Core-prebuilt'] })
rejects = lambda do |name, expected, &block|
  begin
    block.call
  rescue RuntimeError => error
    raise "#{name}: unexpected rejection #{error.message}" unless expected.match?(error.message)
    checks << name
    next
  end
  raise "#{name}: changed input was admitted"
end
graph_rejects = lambda do |name, expected, &mutation|
  altered = make_installer.call
  mutation.call(altered.pods_project)
  rejects.call(name, expected) { MaktabahSystemNativeSources.verify_project!(altered, root) }
end
target = lambda { |project, name| project.targets.find { |item| item.name == name } }
duplicate = lambda do |project, name, type|
  item = project.new(type)
  item.name = name
  project.targets << item
  item
end
graph_rejects.call('Missing helper rejected', /Missing or ambiguous original helper target/) do |project|
  target.call(project, 'React-Core').remove_from_project
end
graph_rejects.call('Duplicate helper rejected', /Missing or ambiguous original helper target/) do |project|
  duplicate.call(project, 'React-Core', Xcodeproj::Project::Object::PBXAggregateTarget)
end
rejects.call('Self helper rejected', /Missing or ambiguous original helper target/) do
  project = make_installer.call.pods_project
  MaktabahSystemNativeSources.helper_target(project, target.call(project, 'React-Core'), 'React-Core')
end
graph_rejects.call('Legacy helper target rejected', /Missing or ambiguous original helper target/) do |project|
  target.call(project, 'React-Core').remove_from_project
  duplicate.call(project, 'React-Core', Xcodeproj::Project::Object::PBXLegacyTarget)
end
graph_rejects.call('Missing provider rejected', /Missing or ambiguous original helper target/) do |project|
  target.call(project, 'React-Core-prebuilt').remove_from_project
end
graph_rejects.call('Duplicate provider rejected', /Missing or ambiguous original helper target/) do |project|
  duplicate.call(project, 'React-Core-prebuilt', Xcodeproj::Project::Object::PBXAggregateTarget)
end
graph_rejects.call('Wrong provider type rejected', /Original React prebuilt helper chain changed/) do |project|
  target.call(project, 'React-Core-prebuilt').remove_from_project
  replacement = duplicate.call(project, 'React-Core-prebuilt', Xcodeproj::Project::Object::PBXNativeTarget)
  facade = target.call(project, 'React-Core')
  facade.dependencies.to_a.each(&:remove_from_project)
  facade.add_dependency(replacement)
end
graph_rejects.call('Changed helper chain rejected', /Original React prebuilt helper chain changed/) do |project|
  helper_target = target.call(project, 'React-Core')
  helper_target.dependencies.to_a.each(&:remove_from_project)
  helper_target.add_dependency(target.call(project, 'ReactNativeDependencies'))
end
graph_rejects.call('Missing original framework copy phase rejected', /Original React helper copy phase/) do |project|
  target.call(project, 'React-Core-prebuilt').shell_script_build_phases.to_a.each(&:remove_from_project)
end
graph_rejects.call('Changed original framework copy phase rejected', /Original React helper copy phase/) do |project|
  target.call(project, 'React-Core-prebuilt').shell_script_build_phases.first.shell_script = 'exit 0'
end
graph_rejects.call('Missing consumer dependency rejected', /Original helper product dependency is missing/) do |project|
  target.call(project, 'AppAuth').dependencies.find { |item| item.target&.name == 'React-Core' }.remove_from_project
end
graph_rejects.call('Missing effective framework path rejected', /Original helper FRAMEWORK_SEARCH_PATHS is missing/) do |project|
  target.call(project, 'AppAuth').build_configurations.first.build_settings['FRAMEWORK_SEARCH_PATHS'] = ['$(inherited)']
end
graph_rejects.call('Missing declared header path rejected', /Original helper HEADER_SEARCH_PATHS is missing/) do |project|
  target.call(project, 'AppAuth').build_configurations.first.build_settings['HEADER_SEARCH_PATHS'] = ['$(inherited)']
end
change_file = lambda do |relative, replacement, name, expected|
  path = root.join(relative)
  original = path.binread
  begin
    path.binwrite(replacement.call(original))
    rejects.call(name, expected) { MaktabahSystemNativeSources.verify!(root, MaktabahSystemNativeSources.resolved_identities(reopened)) }
  ensure
    path.binwrite(original)
  end
end
projected.first.fetch('helperProjection').fetch('headers').each do |header|
  relative = Pathname.new(header.fetch('path')).relative_path_from(root)
  change_file.call(relative, ->(raw) { raw + "\nchanged" }, "Changed slice header rejected: #{relative}",
    /Original prebuilt React helper header changed/)
end
change_file.call('Pods/Local Podspecs/React-Core-prebuilt.podspec.json',
  ->(raw) { JSON.generate(JSON.parse(raw).merge('name' => 'Other-Provider')) },
  'Wrong provider spec identity rejected', /Original React prebuilt helper identities changed/)
change_file.call('Pods/Local Podspecs/React-Core-prebuilt.podspec.json',
  ->(raw) { JSON.generate(JSON.parse(raw).merge('version' => '0.0.0')) },
  'Wrong provider spec version rejected', /Original React prebuilt helper identities changed/)
change_file.call('Pods/Target Support Files/React-Core-prebuilt/React-Core-prebuilt-xcframeworks.sh',
  ->(raw) { raw.sub('install_xcframework "${PODS_ROOT}/React-Core-prebuilt/React.xcframework"', 'install_xcframework "different.xcframework"') },
  'Changed framework copy source rejected', /Original React XCFramework copy input changed/)
check.call('All restored original inputs verify after negative controls',
  MaktabahSystemNativeSources.verify_project!(make_installer.call, root))
puts JSON.pretty_generate(status: 'ACTUAL_COPIED_POD_GRAPH_CONTROLS_PASS_NOT_NATIVE_ACCEPTANCE',
  controls: checks.length, checks: checks, cocoapods: Pod::VERSION, xcodeproj: Xcodeproj::VERSION,
  originalConsumers: projected.map { |entry| entry['target'] }, nativeRuntimeExecuted: false,
  originalDependencyEdited: false, preparedRootEdited: false)
