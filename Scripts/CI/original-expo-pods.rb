# Application consumption of the original normalized Expo/React SDK cohort.
require 'digest'
require 'json'
require 'open3'
require 'pathname'
require_relative 'original-expo-pod-projection'
require 'cocoapods/xcode/xcframework'

module MaktabahOriginalExpoPods
  INPUT_ENV = 'OTZARIA_ORIGINAL_EXPO_POD_INPUTS'.freeze

  # Expo 58 reads package.json for provider generation as well as resolution.
  # Its original manager passes projectRoot only to resolve. Keep the original
  # generator and all of its arguments, adding the already-declared brownfield
  # JS project root to both original provider commands.
  module ProviderProjectRoot
    def base_command_args
      arguments = super
      root = @options[:projectRoot]
      return arguments if root.nil?
      raise 'Original Expo provider already declares another project root' if arguments.include?('--project-root')
      arguments + ['--project-root', root]
    end
  end

  module PrecompiledProjectRoot
    def invoke_autolinking(subcommand, platform:)
      # The original precompiled resolver has no projectRoot parameter. Limit
      # cwd to this unchanged original invocation and restore it afterwards.
      Dir.chdir(MaktabahOriginalExpoPods.provider_project_root.to_s) { super }
    end
  end
  module_function

  def require!(condition, message)
    raise "Original Expo Pods: #{message}" unless condition
  end

  def provider_project_root
    require!(@provider_project_root, 'Original Expo JS project root is not bound')
    @provider_project_root
  end

  def install_provider_project_root!(root)
    require!(defined?(Expo::AutolinkingManager), 'Original Expo provider manager is not loaded')
    js_root = Pathname.new(root).realpath.join('Vendor/SefariaMobile/Upstream').realpath
    require!(@provider_project_root.nil? || @provider_project_root == js_root,
             'Another JS project already owns the original Expo resolver')
    @provider_project_root = js_root
    manager = Expo::AutolinkingManager
    manager.prepend(ProviderProjectRoot) unless manager.ancestors.include?(ProviderProjectRoot)
    require!(defined?(Expo::PrecompiledModules), 'Original Expo precompiled resolver is not loaded')
    resolver = Expo::PrecompiledModules.singleton_class
    resolver.prepend(PrecompiledProjectRoot) unless resolver.ancestors.include?(PrecompiledProjectRoot)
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
    install_provider_project_root!(root)
    receipt
  end

  def pre_install!(installer)
    require!(@receipt, 'Original SDK inputs have not been admitted')
    require!(Digest::SHA256.file(@receipt_path).hexdigest == @receipt_sha, 'Native Pod admission changed')
    HanlinOriginalJSIPodInput.verify_installed!(installer)
    verify_asset_input!(installer, @receipt.fetch('assetNormalizedInventory'))
    project_react_header_map!(installer, @receipt.fetch('reactHeaderModulemap'))
    owners = installer.aggregate_targets.select { |target| target.label == 'Pods-Maktabah-iOS' }
    require!(owners.length == 1, 'Missing main application embedding owner')
    MaktabahOriginalExpoPodProjection.register_embed_owner!(owners.first, @receipt.fetch('embedOwner'))
  end

  def verify_asset_input!(installer, expected_inventory)
    asset_targets = installer.pod_targets.select { |pod| pod.pod_name == 'ExpoAsset' }
    require!(!asset_targets.empty?, 'The original host Asset module is missing')
    asset_directory = installer.sandbox.pod_dir('ExpoAsset').join('ExpoAsset.xcframework')
    require!(HanlinOriginalJSIPodInput.inventory(asset_directory) == expected_inventory,
             'Original static Asset native tree differs from the admitted normalized SDK')
    asset_targets.each do |pod|
      sources = pod.file_accessors.flat_map(&:source_files).uniq
        .reject { |path| %w[.h .hh .hpp .hxx .inc .inl].include?(Pathname.new(path).extname) }
      require!(sources.empty?, 'Another original Asset source compiler was introduced')
      frameworks = pod.file_accessors.flat_map(&:vendored_frameworks).uniq
      require!(frameworks.any? { |path| Pathname.new(path).realpath == asset_directory.realpath },
               'Original Asset module declarations do not use the genuine native framework')
      static = pod.file_accessors.flat_map(&:vendored_static_xcframeworks).uniq
      require!(static.any? { |path| Pathname.new(path).realpath == asset_directory.realpath },
               'Original Asset native implementation is no longer static')
    end
    true
  end

  def project_react_header_map!(installer, proof, verify_only: false)
    require!(proof.fetch('schema') == 'otzaria.original-react-native-header-map/1' &&
             proof.fetch('qualifiedFrameworkModified') == false,
             'Unreviewed React header module map projection')
    staged = proof.fetch('stagedModulemap')
    source = Pathname.new(staged.fetch('path'))
    require!(source.file? && !source.symlink? &&
             source.size == staged.fetch('bytes') &&
             Digest::SHA256.file(source).hexdigest == staged.fetch('sha256'),
             'Staged original React header module map changed')
    require!(proof.fetch('slices').length == 2 &&
             proof.fetch('slices').all? { |item| item.fetch('sha256') == staged.fetch('sha256') },
             'React header map does not belong to both original slices')
    headers = installer.sandbox.pod_dir('React-Core-prebuilt').join('Headers')
    require!(headers.directory? && !headers.symlink? &&
             headers.realpath.to_s.start_with?(installer.sandbox.root.realpath.to_s + '/'),
             'Original React Pod header directory is missing or foreign')
    expected = proof.fetch('headersInventory')
    require!(!expected.key?('module.modulemap'), 'Original SDK header projection already owns another map')
    projected = expected.merge('module.modulemap' => {
      'bytes' => staged.fetch('bytes'), 'sha256' => staged.fetch('sha256')
    })
    observed = HanlinOriginalJSIPodInput.inventory(headers)
    return true if observed == projected
    require!(!verify_only && observed == expected,
             'Original React Pod headers or module map differ from the admitted SDK')
    # The original Pod has already flattened and removed its headers-only
    # XCFramework. Restore only its standalone CocoaPods projection; leave
    # every qualified SDK framework and signature untouched.
    destination = headers.join('module.modulemap')
    File.open(destination, File::WRONLY | File::CREAT | File::EXCL, 0o644) do |file|
      file.write(source.binread)
    end
    require!(HanlinOriginalJSIPodInput.inventory(headers) == projected,
             'Original React header module map projection did not remain exact')
    true
  end

  def post_install!(installer)
    require!(Digest::SHA256.file(@receipt_path).hexdigest == @receipt_sha, 'Native Pod admission changed')
    project_react_header_map!(installer, @receipt.fetch('reactHeaderModulemap'), verify_only: true)
    HanlinOriginalJSIPodInput.verify_installed!(installer)
    MaktabahOriginalExpoPodProjection.install_release_flavor!(installer)
  end
end
