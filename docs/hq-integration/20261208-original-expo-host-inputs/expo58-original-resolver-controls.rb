require 'json'
require 'pathname'
require 'digest'
require 'cocoapods'

root = Pathname.new(ARGV.fetch(0)).realpath
evidence = Pathname.new(ARGV.fetch(1)).realpath
upstream = root.join('Vendor/SefariaMobile/Upstream')
ENV['NODE_PATH'] = upstream.join('node_modules').to_s
require upstream.join('node_modules/expo/scripts/autolinking').to_s
require root.join('Scripts/CI/original-expo-pods').to_s
MaktabahOriginalExpoPods.install_provider_project_root!(root)
MaktabahOriginalExpoPods.install_provider_project_root!(root)
raise 'Provider root differs' unless MaktabahOriginalExpoPods.provider_project_root == upstream

Dir.chdir(root) do
  raise 'This control needs the actual brownfield layout' if File.exist?('package.json')
  observed = Expo::PrecompiledModules.send(:invoke_autolinking, 'resolve', platform: 'apple')
  raise 'Original resolver did not restore app cwd' unless Dir.pwd == root.to_s
  expected = JSON.parse(root.join('host-pods-recovery-492f9042/provider-original02/CAPTURE.json').read).fetch('packages')
  raise 'Original package closure changed' unless observed.fetch('modules').map { |row| row.fetch('packageName') } == expected
  native = Expo::PrecompiledModules.send(:invoke_autolinking, 'react-native-config', platform: 'ios')
  raise 'Original RN resolver belongs to another project' unless native.fetch('root') == upstream.to_s
  raise 'Original RN resolver did not restore app cwd' unless Dir.pwd == root.to_s
  raise 'Original RN native dependency closure is empty' if native.fetch('dependencies').empty?
  result = {'status' => 'ACTUAL_ORIGINAL_PRECOMPILED_PROJECT_ROOT_PASS',
    'packages' => expected, 'reactNativeProjectRoot' => native.fetch('root'),
    'reactNativeDependencies' => native.fetch('dependencies').keys.sort,
    'originalWorkingDirectoryRestored' => true, 'originalInvocationReused' => true,
    'nativeCompilation' => false, 'SDKAdmission' => false,
    'adapterSHA256' => Digest::SHA256.file(root.join('Scripts/CI/original-expo-pods.rb')).hexdigest}
  evidence.join('original-resolver-controls.json').write(JSON.pretty_generate(result) + "\n")
  puts JSON.pretty_generate(result)
end
