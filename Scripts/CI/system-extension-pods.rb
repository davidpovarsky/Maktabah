# Downstream target composition. The original app continues to own the shared
# React/Expo dependency declaration; system hosts inherit the complete closure.
require 'json'
require_relative 'system-extension-native-sources'
require_relative 'system-extension-auth-pods'

def maktabah_system_extension_manifest
  path = File.join(__dir__, '../../Source/ChavrusaText/SystemIntegration/Targets/targets.json')
  JSON.parse(File.read(path))
end

def maktabah_original_auth_application_pod
  root = File.expand_path('../..', __dir__)
  pod 'RNGoogleSignin/Application', :path => MaktabahSystemAuthPods.prepare!(root)
end

def maktabah_system_extension_targets
  maktabah_system_extension_manifest.fetch('targets').each do |definition|
    target definition.fetch('name') do
      inherit! :complete
      pod 'RNGoogleSignin/SystemExtension', :path => MaktabahSystemAuthPods.package_path(File.expand_path('../..', __dir__)).to_s
    end
  end
end

def verify_maktabah_system_extension_pods!(installer)
  # Validate the serialized project as well as CocoaPods' in-memory objects.
  # A successful post-install hook alone cannot detect a reused object UUID.
  saved = Xcodeproj::Project.open(installer.pods_project.path)
  unless saved.root_object.isa == 'PBXProject' &&
         saved.native_targets.map(&:name).sort == installer.pods_project.native_targets.map(&:name).sort
    raise 'Serialized original engine Pods graph changed during installation'
  end
  MaktabahSystemNativeSources.verify_project!(installer, File.expand_path('../..', __dir__))
  MaktabahSystemAuthPods.verify_project!(installer, File.expand_path('../..', __dir__))
  required = %w[Expo ExpoModulesCore React-Core React-RCTAppDelegate ReactAppDependencyProvider hermes-engine]
  maktabah_system_extension_manifest.fetch('targets').each do |definition|
    name = definition.fetch('name')
    aggregate = installer.aggregate_targets.find { |item| item.target_definition.name == name }
    raise "Missing original engine Pods aggregate for #{name}" unless aggregate
    raise "Incomplete dependency inheritance for #{name}" unless aggregate.target_definition.inheritance.to_s == 'complete'
    actual = aggregate.pod_targets.map { |pod| pod.root_spec.name }.uniq
    missing = required - actual
    raise "Missing original engine products for #{name}: #{missing.join(', ')}" unless missing.empty?
    native = aggregate.user_project.native_targets.find { |item| item.name == name }
    raise "Missing native system host #{name}" unless native
    unless native.product_reference && File.extname(native.product_reference.path) == '.appex'
      raise "Original extension-safe runtime requires an .appex product for #{name}"
    end
    native.build_configurations.each do |configuration|
      wrapper = configuration.build_settings['WRAPPER_EXTENSION']
      raise "Unexpected system host wrapper for #{name}" unless wrapper.nil? || wrapper == 'appex'
      unless configuration.build_settings['APPLICATION_EXTENSION_API_ONLY'] == 'YES'
        raise "Extension API checks must remain enabled for #{name}/#{configuration.name}"
      end
      unless configuration.build_settings['CODE_SIGN_ENTITLEMENTS'] == definition.fetch('entitlements')
        raise "Wrong original App Group entitlement source for #{name}"
      end
    end
    # Expo's normal configure build phase regenerates its provider from this
    # target's CODE_SIGN_ENTITLEMENTS. Never borrow the app's generated provider.
    phase = native.shell_script_build_phases.find { |item| item.name == '[Expo] Configure project' }
    raise "Missing per-host Expo provider generation for #{name}" unless phase
  end
end
