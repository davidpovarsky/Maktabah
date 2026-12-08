# Actual original Expo resolver/podspec/downloader on authenticated producer
# artifacts. This does not invoke SDK admission, pod install, or native builds.
require 'json'
require 'pathname'
require 'digest'
require 'cocoapods'
require 'cocoapods-downloader'

input = JSON.parse(File.read(ARGV.fetch(0)))
root = Pathname.new(input.fetch('root')).realpath
output = Pathname.new(input.fetch('output')).realpath
upstream = root.join('Vendor/SefariaMobile/Upstream')
ENV['NODE_PATH'] = upstream.join('node_modules').to_s
ENV['EXPO_USE_PRECOMPILED_MODULES'] = '1'
ENV['RCT_USE_PREBUILT_RNCORE'] = '1'
ENV['EXPO_PRECOMPILED_FLAVOR'] = 'release'
ENV['EXPO_PRECOMPILED_MODULES_PATH'] = input.fetch('precompiled')
require upstream.join('node_modules/expo/scripts/autolinking').to_s
require root.join('Scripts/CI/original-expo-pods').to_s
helper = input.fetch('originalJSIHelper')
raise 'Original inventory authority changed' unless Digest::SHA256.file(helper.fetch('path')).hexdigest == helper.fetch('sha256')
require helper.fetch('path')
MaktabahOriginalExpoPods.install_provider_project_root!(root)
Expo::PrecompiledModules.configure(target_platform: 'ios')
checks = []
check = ->(name, &block) { raise name unless block.call; checks << name }

Dir.chdir(root) do
  podspec = upstream.join('node_modules/expo-asset/ios/ExpoAsset.podspec')
  original = Pod::Specification.from_file(podspec)
  spec = Expo::PrecompiledModules.patch_spec_for_prebuilt(original)
  expected_source = 'file://' + input.fetch('archive').fetch('path')
  check.call('original resolver selects genuine locally authenticated Asset archive') {
    spec.source[:http] == expected_source && spec.source[:flatten] == false &&
      Expo::PrecompiledModules.has_prebuilt_xcframework?('ExpoAsset')
  }
  check.call('original Asset module identity metadata and dependencies remain exact') {
    %w[name version summary description license authors homepage platforms swift_versions dependencies].all? {
      |key| original.to_hash[key] == spec.to_hash[key]
    } && spec.dependencies.map(&:name) == ['ExpoModulesCore']
  }
  check.call('original precompiled source-free prepare and switch routes remain active') {
    !spec.to_hash.key?('source_files') && !spec.prepare_command.to_s.empty? &&
      !Array(spec.script_phases).empty? && spec.consumer(:ios).vendored_frameworks == ['ExpoAsset.xcframework']
  }
  sandbox = Pod::Sandbox.new(output.join('Pods'))
  sandbox.prepare
  destination = sandbox.pod_dir('ExpoAsset')
  destination.mkpath
  source = spec.source.transform_keys(&:to_sym)
  Pod::Downloader::Http.new(destination, source.fetch(:http), source.reject { |key, _| key == :http }).download
  log = output.join('original-prepare.log')
  ok = system('/bin/sh', '-ec', spec.prepare_command, chdir: destination.to_s,
              out: log.to_s, err: [:child, :out])
  raise "Original Asset prepare failed: #{log}" unless ok
  expected_inventory = input.fetch('inventory')
  actual = HanlinOriginalJSIPodInput.inventory(destination.join('ExpoAsset.xcframework'))
  check.call('every genuine framework member survives original downloader and prepare') { actual == expected_inventory }
  accessor = Pod::Sandbox::FileAccessor.new(destination, spec.consumer(:ios))
  check.call('original CocoaPods classification sees the static native XCFramework') {
    accessor.vendored_static_xcframeworks == [destination.join('ExpoAsset.xcframework')] &&
      accessor.vendored_dynamic_frameworks.empty?
  }
  podfile = Pod::Podfile.new do
    self.platform :ios, '27.0'
    target 'Maktabah-iOS' do
      self.project 'Maktabah.xcodeproj'
    end
  end
  target = Pod::PodTarget.new(sandbox, Pod::BuildType.static_library,
    { 'Debug' => :debug, 'Release' => :release }, [], Pod::Platform.new(:ios, '27.0'),
    [spec], [podfile.target_definitions.fetch('Maktabah-iOS')], [accessor])
  installer = Struct.new(:pod_targets, :sandbox).new([target], sandbox)
  check.call('actual pre-install Asset inventory and source-free contract passes') {
    MaktabahOriginalExpoPods.verify_asset_input!(installer, expected_inventory)
  }
  begin
    MaktabahOriginalExpoPods.verify_asset_input!(installer, expected_inventory.merge('unexpected' => {}))
    raise 'Changed Asset native member inventory was admitted'
  rescue RuntimeError => error
    raise unless error.message.include?('Original static Asset native tree differs')
    checks << 'changed native inventory is rejected'
  end
  record = {
    'status' => 'PASS_ORIGINAL_ASSET_PRECOMPILED_INPUT_ROUTE', 'checks' => checks,
    'originalPodspecSHA256' => Digest::SHA256.file(podspec).hexdigest,
    'source' => source, 'inventoryMembers' => actual.size,
    'cocoapods' => Pod::VERSION, 'downloader' => Pod::Downloader::VERSION,
    'nativeCompilation' => false, 'SDKAdmission' => false, 'actualAppOwnershipObserved' => false
  }
  output.join('ORIGINAL-INPUT-RESULT.json').write(JSON.pretty_generate(record) + "\n")
  puts JSON.pretty_generate(record)
end
