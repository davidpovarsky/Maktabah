# Application consumption of the original normalized Expo/React SDK cohort.
require 'digest'
require 'json'
require 'open3'
require 'pathname'
require_relative 'original-expo-pod-projection'

module MaktabahOriginalExpoPods
  INPUT_ENV = 'OTZARIA_ORIGINAL_EXPO_POD_INPUTS'.freeze
  module_function

  def require!(condition, message)
    raise "Original Expo Pods: #{message}" unless condition
  end

  def configure!(root)
    root = Pathname.new(root).realpath
    require!(@root.nil? || @root == root, 'Another application already owns this Pod process')
    receipt_path = ENV.fetch(INPUT_ENV) { root.join('.build/ci/original-expo-pods/pod-inputs.json').to_s }
    receipt_path = Pathname.new(receipt_path).expand_path(root)
    require!(receipt_path.file? && !receipt_path.symlink?,
             'Prepare original_expo_pod_inputs.py with the actual normalized catalog and SDK admission before pod install')
    python = ENV.fetch('OTZARIA_NATIVE_INPUT_PYTHON', '/opt/homebrew/opt/python@3.12/bin/python3.12')
    output, status = Open3.capture2e(python, '-B', root.join('Scripts/CI/original_expo_pod_inputs.py').to_s,
                                    '--root', root.to_s, '--verify', receipt_path.to_s)
    require!(status.success?, "Original normalized SDK input admission failed: #{output}")
    receipt = JSON.parse(receipt_path.read)
    require!(receipt.fetch('frameworkBytesModified') == false && receipt.fetch('nativeCompilationPerformed') == false &&
             receipt.fetch('wholeNormalizedInventoryEqual') == true, 'Unexpected native input composition')
    receipt.fetch('environment').each do |key, value|
      require!(!ENV.key?(key) || ENV[key] == value, "Conflicting original native dependency input: #{key}")
      ENV[key] = value
    end
    helper = receipt.fetch('jsiFacadeHelper')
    require!(Digest::SHA256.file(helper.fetch('path')).hexdigest == helper.fetch('sha256'),
             'Original manufacturer JSI consumer changed')
    require helper.fetch('path')
    original = receipt.fetch('originalJSIPodspec')
    archive = receipt.fetch('archives').fetch('ExpoModulesJSI')
    HanlinOriginalJSIPodInput.configure!(root: root, original_podspec: original.fetch('path'),
      podspec_sha256: original.fetch('sha256'), archive: archive.fetch('path'), archive_sha256: archive.fetch('sha256'),
      expected_inventory: receipt.fetch('jsiNormalizedInventory'),
      output: receipt_path.dirname.join('ExpoModulesJSI.podspec.json'))
    @root, @receipt, @receipt_path = root, receipt, receipt_path
    @receipt_sha = Digest::SHA256.file(receipt_path).hexdigest
    MaktabahOriginalExpoPodProjection.install_original_generator_hooks!
    receipt
  end

  def pre_install!(installer)
    require!(@receipt, 'Original SDK inputs have not been admitted')
    require!(Digest::SHA256.file(@receipt_path).hexdigest == @receipt_sha, 'Native Pod admission changed')
    HanlinOriginalJSIPodInput.verify_installed!(installer)
    owners = installer.aggregate_targets.select { |target| target.label == 'Pods-Maktabah-iOS' }
    require!(owners.length == 1, 'Missing main application embedding owner')
    MaktabahOriginalExpoPodProjection.register_embed_owner!(owners.first, @receipt.fetch('embedOwner'))
  end

  def post_install!(installer)
    HanlinOriginalJSIPodInput.verify_installed!(installer)
    MaktabahOriginalExpoPodProjection.install_release_flavor!(installer)
  end
end
