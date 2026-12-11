#!/usr/bin/env ruby
# Use CocoaPods' original Xcodeproj dependency; never apply a global xcconfig.
require 'json'
require 'digest'
require 'shellwords'
require 'xcodeproj'
require_relative 'original_editor_shared_product_ownership'

project_file, plan_file, receipt_file = ARGV
raise 'Expected project, exact app plan and receipt paths' unless ARGV.length == 3
plan = JSON.parse(File.read(plan_file))
original_bytes = File.binread(project_file)
raise 'Generated project changed before SDK integration' unless Digest::SHA256.hexdigest(original_bytes) == plan.fetch('before_project_sha256')
before = Xcodeproj::Plist.read_from_path(project_file)
project = Xcodeproj::Project.open(File.dirname(project_file))
targets = project.targets.select { |target| target.name == 'Maktabah-iOS' }
raise 'Missing or ambiguous original app target' unless targets.length == 1
target = targets.first
raise 'Target is not the original app' unless target.product_type == 'com.apple.product-type.application'
configs = target.build_configurations.select { |config| config.name == 'Debug' }
raise 'Missing or ambiguous original Debug configuration' unless configs.length == 1
config = configs.first
raise 'App bundle identity differs' unless config.build_settings.fetch('PRODUCT_BUNDLE_IDENTIFIER') == plan.fetch('bundle')
raise 'Wrong SDK app plan' unless plan.fetch('target') == target.name
raise 'Unsafe distribution path' unless plan.fetch('distribution_root').match?(%r{\Abuild/[A-Za-z0-9_./+-]+\z}) && !plan.fetch('distribution_root').split('/').include?('..')
raise 'Unsafe evidence path' unless plan.fetch('evidence').match?(%r{\Abuild/[A-Za-z0-9_./+-]+\z}) && !plan.fetch('evidence').split('/').include?('..')
raise 'Missing exact admission receipt digest' unless plan.fetch('receipt_sha256').match?(/\A[a-f0-9]{64}\z/)
names = plan.fetch('dynamic_frameworks')
raise 'Invalid actual dynamic SDK product list' unless names.is_a?(Array) && names.uniq == names && names.include?('AnytypeOriginalEditor.framework') && names.all? { |name| name.match?(/\A[A-Za-z0-9_.+-]+\.framework\z/) }

shared = plan.fetch('admission_schema', 1) == 3
removed_object_ids = []
shared_product_ids = []
shared_build_file_ids = []
shared_framework_phase = nil
preserved_shared_product_owners = {}
pod_source_proof = {}
pod_projection_path = nil
pod_projection_before = nil
pod_projection_after = nil
source_root = File.expand_path('..', File.dirname(project_file))

def comparable_pod_sources(route)
  # Each genuine producer keeps its own resolved Git object-store evidence.
  # Source identity compares all other fields, including every file and revision.
  route.fetch('pod_source_contracts').transform_values do |source|
    source.reject { |key, _| key == 'git_object_resolution' }
  end
end


def comparable_pod_projection(variant, source_root, require_static_owner)
  route = variant.fetch('shared_pod_link_route')
  projection = route.reject { |key, _| key == 'pod_source_contracts' }
  field = 'original_expo_static_ownership'
  unless route.key?(field)
    raise 'Missing original static ownership for the active Podfile' if require_static_owner
    return projection
  end
  proof = route.fetch(field)
  expected_keys = ['schema', 'module', 'platform', 'admissionPath', 'admissionSHA256',
                   'owner', 'ownerBinary', 'staticBinary', 'publicSymbols', 'nativeBuildAcceptance']
  raise 'Invalid original static ownership proof' unless proof.is_a?(Hash) &&
    proof.keys.sort == expected_keys.sort &&
    proof.fetch('schema') == 'otzaria.original-expo-static-owner/1' &&
    proof.fetch('module') == 'ExpoAsset' && proof.fetch('owner') == 'AnytypeOriginalEditor.framework' &&
    proof.fetch('nativeBuildAcceptance') == false
  symbols = proof.fetch('publicSymbols')
  raise 'Invalid original static Asset ABI' unless symbols.is_a?(Array) &&
    symbols.all? { |symbol| symbol.is_a?(String) && symbol.start_with?('_$s9ExpoAsset', '_$S9ExpoAsset') } &&
    symbols == symbols.uniq.sort && symbols.include?('_$s9ExpoAsset0B6ModuleCMa')
  ['evidence', 'distribution_root'].each do |key|
    path = variant.fetch(key)
    raise 'Unsafe original static ownership variant path' unless path.is_a?(String) &&
      path.match?(%r{\Abuild/[A-Za-z0-9_./+-]+\z}) && !path.split('/').include?('..')
  end
  raise 'Invalid original variant receipt digest' unless
    variant.fetch('receipt_sha256').match?(/\A[a-f0-9]{64}\z/)
  receipt_path = File.join(source_root, variant.fetch('evidence'), 'distribution-admission.json')
  raise 'Original variant admission receipt changed' unless
    Digest::SHA256.file(receipt_path).hexdigest == variant.fetch('receipt_sha256')
  admitted = JSON.parse(File.read(receipt_path))
  expected_schema = case variant.fetch('configuration')
                    when 'Debug' then 3
                    when 'Release' then 'otzaria.original-editor.production-admission/1'
                    else raise 'Unreviewed original static ownership configuration'
                    end
  raise 'Original static ownership is not bound to this variant receipt' unless
    admitted.fetch('schema') == expected_schema && admitted.fetch('source_sha') == variant.fetch('source_sha') &&
    admitted.fetch('distribution_root') == variant.fetch('distribution_root') &&
    admitted.fetch('dynamic_frameworks') == variant.fetch('dynamic_frameworks') &&
    admitted.fetch('shared_pod_link_route') == route &&
    admitted.fetch('shared_host_sources').fetch(field) == proof
  admission_path = admitted.fetch('admission_path')
  raise 'Unsafe original variant admission source' unless
    admission_path.match?(%r{\AScripts/CI/[A-Za-z0-9_.+-]+\.json\z})
  admission_file = File.join(source_root, admission_path)
  raise 'Original variant admission source changed' unless
    Digest::SHA256.file(admission_file).hexdigest == admitted.fetch('admission_sha256')
  input = JSON.parse(File.read(admission_file))
  raise 'Static ownership borrowed another configuration or platform' unless
    proof.fetch('admissionPath') == admission_path &&
    proof.fetch('admissionSHA256') == admitted.fetch('admission_sha256') &&
    proof.fetch('platform') == variant.fetch('platform') &&
    input.fetch('configuration', 'Debug') == variant.fetch('configuration') &&
    input.fetch('platform', 'iphonesimulator') == variant.fetch('platform') &&
    input.fetch('source_sha') == variant.fetch('source_sha') &&
    input.fetch('distribution_root') == variant.fetch('distribution_root')
  names = variant.fetch('dynamic_frameworks')
  raise 'Original static framework ownership changed' unless
    names.include?('AnytypeOriginalEditor.framework') &&
    (names & ['ExpoUI.framework', 'ExpoAsset.framework']).empty?
  {'ownerBinary' => 'AnytypeOriginalEditor', 'staticBinary' => 'ExpoAsset'}.each do |field_name, module_name|
    record = proof.fetch(field_name)
    binary = File.realpath(File.join(source_root, variant.fetch('distribution_root'),
                                    'Frameworks', module_name + '.framework', module_name))
    raise 'Original static ownership binary witness changed' unless record.is_a?(Hash) &&
      record.keys.sort == ['bytes', 'path', 'sha256'] && record.fetch('path') == binary &&
      File.file?(binary) && !File.symlink?(binary) &&
      File.size(binary) == record.fetch('bytes') && Digest::SHA256.file(binary).hexdigest == record.fetch('sha256')
  end
  # These witnesses are now bound to their own authenticated, physical variant.
  # The common projection still compares every ABI and source/link/Swift field.
  projection[field] = proof.reject do |key, _|
    ['admissionPath', 'admissionSHA256', 'platform', 'ownerBinary', 'staticBinary'].include?(key)
  end
  projection
end

release_variants = plan.fetch('release_variants', {})
variant_pod_projections = {}
variant_static_ownership = {}
if shared
  podfile = File.join(source_root, 'Podfile')
  require_static_owner = File.file?(podfile) && File.binread(podfile).include?('MaktabahOriginalExpoPods.configure!(__dir__)')
  ({'debug-simulator' => plan}.merge(release_variants)).each do |name, variant|
    variant_pod_projections[name] = comparable_pod_projection(variant, source_root, require_static_owner)
    proof = variant.fetch('shared_pod_link_route')['original_expo_static_ownership']
    variant_static_ownership[name] = proof if proof
  end
end
release_config = nil
release_pod_path = nil
release_pod_before = nil
release_pod_after = nil
unless release_variants.empty?
  raise 'Incomplete original SDK Release routes' unless release_variants.keys.sort == ['release-device', 'release-simulator'] && shared
  release_configs = target.build_configurations.select { |item| item.name == 'Release' }
  raise 'Missing or ambiguous app Release configuration' unless release_configs.length == 1
  release_config = release_configs.first
  raise 'Release app bundle identity differs' unless release_config.build_settings.fetch('PRODUCT_BUNDLE_IDENTIFIER') == plan.fetch('bundle')
  release_variants.each do |name, variant|
    platform = name == 'release-device' ? 'iphoneos' : 'iphonesimulator'
    raise 'Wrong original SDK Release source/platform' unless variant.fetch('configuration') == 'Release' &&
      variant.fetch('platform') == platform && variant.fetch('source_sha') == plan.fetch('source_sha') &&
      variant.fetch('target') == target.name && variant.fetch('bundle') == plan.fetch('bundle') && variant.fetch('admission_schema') == 3
    ['distribution_root', 'evidence'].each do |key|
      path = variant.fetch(key)
      raise 'Unsafe Release SDK path' unless path.match?(%r{\Abuild/[A-Za-z0-9_./+-]+\z}) && !path.split('/').include?('..')
    end
    raise 'Missing Release admission digest' unless variant.fetch('receipt_sha256').match?(/\A[a-f0-9]{64}\z/)
    products = variant.fetch('dynamic_frameworks')
    raise 'Invalid Release dynamic products' unless products.is_a?(Array) && products.uniq == products &&
      products.include?('AnytypeOriginalEditor.framework') && products.all? { |name| name.match?(/\A[A-Za-z0-9_.+-]+\.framework\z/) }
    raise 'Release source-sharing contract differs' unless variant.fetch('shared_runtime').fetch('host_products') == plan.fetch('shared_runtime').fetch('host_products')
    raise 'Release SDK implementation ownership differs' unless variant.fetch('shared_runtime')['implementation_modules'] ==
      plan.fetch('shared_runtime')['implementation_modules']
  end
  sim_route = release_variants.fetch('release-simulator').fetch('shared_pod_link_route')
  device_route = release_variants.fetch('release-device').fetch('shared_pod_link_route')
  sim_projection = variant_pod_projections.fetch('release-simulator')
  device_projection = variant_pod_projections.fetch('release-device')
  shared_pod_sources = comparable_pod_sources(sim_route)
  raise 'Release platforms do not share exact Pod sources/link projection' unless sim_projection == device_projection &&
    shared_pod_sources == comparable_pod_sources(device_route) &&
    shared_pod_sources == comparable_pod_sources(plan.fetch('shared_pod_link_route')) &&
    sim_projection['original_expo_static_ownership'] == variant_pod_projections.fetch('debug-simulator')['original_expo_static_ownership']
  path = 'Pods/Target Support Files/Pods-Maktabah-iOS/Pods-Maktabah-iOS.release.xcconfig'
  raise 'Unreviewed Release Pod configuration' unless sim_route.fetch('path') == path
  release_pod_path = File.join(source_root, path)
  raise 'Release app does not inherit its original Pod configuration' unless release_config.base_configuration_reference &&
    File.realpath(release_config.base_configuration_reference.real_path) == File.realpath(release_pod_path)
  release_pod_before = File.binread(release_pod_path)
  raise 'Release Pod configuration changed' unless Digest::SHA256.hexdigest(release_pod_before) == sim_route.fetch('before_sha256')
  old_line, new_line = sim_route.fetch('before_line'), sim_route.fetch('after_line')
  raise 'Ambiguous Release Pod link preimage' unless release_pod_before.scan(Regexp.new(Regexp.escape(old_line))).length == 1
  release_pod_after = release_pod_before.sub(old_line, new_line)
  raise 'Release Pod projection changed another input' unless Digest::SHA256.hexdigest(release_pod_after) == sim_route.fetch('after_sha256') &&
    release_pod_after.sub(new_line, old_line) == release_pod_before && sim_route.fetch('other_linker_inputs_unchanged') == true
end

if shared
  contract = plan.fetch('shared_runtime')
  raise 'Unbound native shared provider' unless contract.fetch('producer_identity').fetch('source_sha') == plan.fetch('source_sha')
  products = contract.fetch('host_products')
  raise 'Wrong shared Host product membership' unless products == [
    'HanlinHostContracts', 'HanlinAgentCore', 'HanlinChatCore', 'HanlinScriptUI',
    'HanlinChatUI', 'HanlinPresentationKit', 'HanlinRichUI', 'HanlinPlatformContracts',
    'FloatingPanel', 'TorahInspectorCore', 'TorahInspectorUI', 'ZIPFoundation'
  ]
  dependencies = target.package_product_dependencies.select { |item| products.include?(item.product_name) }
  raise 'Shared Host product is missing or repeated' unless dependencies.map(&:product_name).sort == products.sort
  phases = target.build_phases.select { |item| item.isa == 'PBXFrameworksBuildPhase' }
  raise 'Ambiguous original app framework link phase' unless phases.length == 1
  shared_framework_phase = phases.first
  build_files = shared_framework_phase.files.select { |item| dependencies.include?(item.product_ref) }
  raise 'Missing original shared package link input' unless build_files.map { |item| item.product_ref.product_name }.sort == products.sort
  old_objects = before.fetch('objects')
  ownership_inputs = dependencies.map do |dependency|
    link = build_files.find { |item| item.product_ref == dependency }
    { 'uuid' => dependency.uuid, 'name' => dependency.product_name, 'link_uuid' => link.uuid }
  end
  preserved_shared_product_owners = OriginalEditorSharedProductOwnership.plan(
    old_objects, target.uuid, shared_framework_phase.uuid, ownership_inputs)
  shared_product_ids = dependencies.map(&:uuid)
  shared_build_file_ids = build_files.map(&:uuid)
  removed_object_ids = (shared_product_ids - preserved_shared_product_owners.keys) + shared_build_file_ids

  route = plan.fetch('shared_pod_link_route')
  expected_path = 'Pods/Target Support Files/Pods-Maktabah-iOS/Pods-Maktabah-iOS.debug.xcconfig'
  raise 'Unreviewed generated CocoaPods configuration' unless route.fetch('path') == expected_path
  pod_projection_path = File.join(source_root, expected_path)
  raise 'App does not inherit the selected Debug Pod configuration' unless config.base_configuration_reference &&
    File.realpath(config.base_configuration_reference.real_path) == File.realpath(pod_projection_path)
  pod_projection_before = File.binread(pod_projection_path)
  raise 'Generated Pod configuration changed before admission' unless Digest::SHA256.hexdigest(pod_projection_before) == route.fetch('before_sha256')
  old_line, new_line = route.fetch('before_line'), route.fetch('after_line')
  raise 'Ambiguous exact Pod linker preimage' unless pod_projection_before.scan(Regexp.new(Regexp.escape(old_line))).length == 1
  pod_projection_after = pod_projection_before.sub(old_line, new_line)
  raise 'Generated Pod linker transformation differs' unless
    Digest::SHA256.hexdigest(pod_projection_after) == route.fetch('after_sha256') &&
    pod_projection_after.sub(new_line, old_line) == pod_projection_before &&
    route.fetch('other_linker_inputs_unchanged') == true

  pod_project_file = File.join(source_root, 'Pods/Pods.xcodeproj/project.pbxproj')
  pod_project_before = File.binread(pod_project_file)
  pod_project = Xcodeproj::Project.open(File.dirname(pod_project_file))
  contracts = route.fetch('pod_source_contracts')
  raise 'Missing exact Pod source contracts' unless contracts.keys.sort == route.fetch('shared_pod_libraries').sort
  contracts.each do |pod, source_contract|
    candidates = pod_project.targets.select { |item| item.name == pod }
    raise "Ambiguous actual Pod target: #{pod}" unless candidates.length == 1
    pod_target = candidates.first
    sources = pod_target.build_phases.select { |item| item.isa == 'PBXSourcesBuildPhase' }
    raise "Missing actual Pod sources phase: #{pod}" unless sources.length == 1
    actual_sources, generated_sources = {}, {}
    pod_root = File.realpath(File.join(source_root, 'Pods', pod))
    sources.first.files.each do |item|
      raise "Missing actual Pod source reference: #{pod}" unless item.file_ref
      source = File.realpath(item.file_ref.real_path)
      content = File.binread(source)
      if source.start_with?(pod_root + '/')
        relative = source.delete_prefix(pod_root + '/')
        expected = source_contract.fetch('files').fetch(relative)
        raise "Host compiles different shared source: #{pod}/#{relative}" unless
          content.bytesize == expected.fetch('bytes') && Digest::SHA256.hexdigest(content) == expected.fetch('sha256')
        raise 'Repeated actual shared Pod source' if actual_sources.key?(relative)
        actual_sources[relative] = expected.fetch('sha256')
      else
        dummy = File.join(source_root, 'Pods/Target Support Files', pod, pod + '-dummy.m')
        expected_dummy = "#import <Foundation/Foundation.h>\n@interface PodsDummy_#{pod} : NSObject\n@end\n@implementation PodsDummy_#{pod}\n@end\n"
        raise "Unreviewed generated shared Pod implementation: #{source}" unless source == File.realpath(dummy) && content == expected_dummy
        generated_sources[source.delete_prefix(source_root + '/')] = Digest::SHA256.hexdigest(content)
      end
    end
    raise "Empty original Pod implementation: #{pod}" if actual_sources.empty?
    pod_source_proof[pod] = { 'revision' => source_contract.fetch('revision'),
                             'actual_sources' => actual_sources, 'unchanged_generated_dummy_sources' => generated_sources }
  end
  raise 'Inspecting original Pod targets changed their project' unless File.binread(pod_project_file) == pod_project_before
  build_files.each(&:remove_from_project)
  dependencies.each do |dependency|
    if preserved_shared_product_owners.key?(dependency.uuid)
      target.package_product_dependencies.delete(dependency)
    else
      dependency.remove_from_project
    end
  end
end

def append_settings(settings, key, additions)
  previous = settings[key]
  # These app settings are arrays in the original generated project, or absent.
  # Do not reinterpret an arbitrary new string/xcconfig expression silently.
  raise "Unexpected existing app setting shape: #{key}" unless previous.nil? || previous.is_a?(Array) || previous == '$(inherited)'
  items = previous.nil? || previous == '$(inherited)' ? ['$(inherited)'] : previous.dup
  additions.each { |value| items << value unless items.include?(value) }
  settings[key] = items
end

def append_variant_settings(settings, key, suffix, additions)
  qualified_key = key + suffix
  settings[qualified_key] = Marshal.load(Marshal.dump(settings[key])) if !suffix.empty? && !settings.key?(qualified_key) && settings.key?(key)
  append_settings(settings, qualified_key, additions)
end

def configure_sdk_variant(config, plan, before, shared, suffix = '')
  root = '$(SRCROOT)/' + plan.fetch('distribution_root')
  settings = config.build_settings
  names = plan.fetch('dynamic_frameworks')
  owned_source_products = []
  if shared && plan.fetch('host_clang_context', {}).key?('application_shared_clang')
    # The admitted SDK embed phase owns these dynamic frameworks.
    settings['PACKAGE_SKIP_AUTO_EMBEDDING_DYNAMIC_BINARY_FRAMEWORKS' + suffix] = 'YES'
    owned_source_products = names & %w[HanlinExpoNativeCore.framework HanlinNodeBridge.framework]
    modules = plan.fetch('shared_runtime').fetch('implementation_modules')
    raise 'Invalid admitted SDK implementation modules' unless modules.is_a?(Array) && !modules.empty? &&
      modules.uniq == modules && modules.all? { |name| name.is_a?(String) && name.match?(/\A[A-Za-z_][A-Za-z0-9_]*\z/) }
    # SwiftPM still builds these dependencies for host-only products.
    # The admitted SDK supplies their implementation when the app links.
    sdk_owned_objects = modules.map { |name| "#{name}.o" }
    # The SDK supplies these Swift extensions, cmark and Objective-C math.
    # Its separately admitted Logging framework supplies the Logging ABI.
    sdk_owned_objects += %w[HanlinScriptExtensions.o cmark-gfm.o cmark-gfm-extensions.o iosMath.o Logging.o]
    exclusions = owned_source_products + sdk_owned_objects
    # The Pod projection already removes the explicit Asset link. Prevent
    # SwiftPM from independently adding the same static implementation.
    if plan.fetch('shared_pod_link_route').key?('original_expo_static_ownership')
      exclusions += %w[ExpoAsset.framework ExpoAsset.xcframework]
    end
    append_variant_settings(settings, 'EXCLUDED_SOURCE_FILE_NAMES', suffix, exclusions)
  end
  search_paths = {
    'FRAMEWORK_SEARCH_PATHS' => '/Frameworks',
    'SWIFT_INCLUDE_PATHS' => '/Modules',
    'LIBRARY_SEARCH_PATHS' => '/Libraries',
    'HEADER_SEARCH_PATHS' => '/Include'
  }
  if [2, 3].include?(plan.fetch('admission_schema', 1))
    context = plan.fetch('clang_import_context')
    raise 'Unbound original Clang context' unless context.fetch('producer_identity').fetch('source_sha') == plan.fetch('source_sha')
    maps, headers = context.fetch('module_maps'), context.fetch('header_search_paths')
    safe_path = lambda { |value| value.is_a?(String) && value.match?(%r{\A(?:[A-Za-z0-9_.+-]+/)*[A-Za-z0-9_.+-]+\z}) && !value.split('/').any? { |part| ['.', '..'].include?(part) } }
    raise 'Wrong original Clang module-map closure' unless maps.is_a?(Array) && (shared ? (1..128).include?(maps.length) : maps.length == 19) && maps.uniq == maps && maps.all? { |path| safe_path.call(path) && path.start_with?('Clang/') && path.end_with?('.modulemap') }
    raise 'Wrong original Clang header-root closure' unless headers.is_a?(Array) && (shared ? (1..256).include?(headers.length) : headers.length == 19) && headers.uniq == headers && headers.all? { |path| safe_path.call(path) && (path == 'Include' || path.start_with?('Clang/Packages/')) }
    import_root = root
    generated_maps = []
    if plan.key?('host_clang_context')
      host = plan.fetch('host_clang_context')
      raise 'Unbound host Clang context' unless host.fetch('producer_identity') == context.fetch('producer_identity')
      raise 'Unresolved host Clang runtime collision' unless host.fetch('status') == 'HOST_CLANG_CONTEXT_COMPOSED' && host.fetch('runtime_collisions') == []
      maps, headers = host.fetch('module_maps'), host.fetch('header_search_paths')
      application_maps, application_headers = [], []
      if host.key?('application_shared_clang')
        application = host.fetch('application_shared_clang')
        rows = application.fetch('rows')
        raise 'Unbound Application Clang ownership table' unless shared &&
          application.fetch('schema') == 'otzaria.application-shared-clang/1' &&
          application.fetch('map_count') == 32 && application.fetch('header_root_count') == 33 &&
          application.fetch('actual_generated_map_observation_required') == true &&
          application.fetch('existing_single_implementation_symbol_checks_required') == true &&
          rows.is_a?(Array) && rows.length == 15
        application_maps = rows.map { |row| row.fetch('host_map') }
        application_headers = rows.map { |row| row.fetch('host_header_root') }
        generated_maps = rows.select { |row| row.fetch('xcode_generated') }.map { |row| row.fetch('host_map') }
        expected_generated = ['TreeSitter', 'TreeSitterBash', 'IOSSystemStreamBridge', 'CQuickJS'].map do |name|
          '$(OBJROOT)/GeneratedModuleMaps-$(PLATFORM_NAME)/' + name + '.modulemap'
        end
        raise 'Unreviewed Xcode generated Application map' unless generated_maps == expected_generated &&
          application_maps.uniq == application_maps && application_headers.uniq == application_headers &&
          (application_maps - maps).empty? && (application_headers - headers).empty?
      end
      raise 'Wrong host Clang module closure' unless maps.is_a?(Array) && maps.length == context.fetch('module_maps').length && maps.uniq == maps && maps.all? { |path| generated_maps.include?(path) || (safe_path.call(path) && (path.start_with?('build/') || (shared && path.start_with?('Pods/Headers/Public/')) || (application_maps.include?(path) && path.start_with?('Vendor/HanlinSDK/'))) && path.end_with?('.modulemap')) }
      raise 'Wrong host Clang header closure' unless headers.is_a?(Array) && headers.length == context.fetch('header_search_paths').length && headers.uniq == headers && headers.all? { |path| safe_path.call(path) && (path.start_with?('build/') || (shared && path.start_with?('Pods/Headers/Public/')) || (application_headers.include?(path) && path.start_with?('Vendor/HanlinSDK/'))) }
      import_root = '$(SRCROOT)'
    end
    search_paths.delete('HEADER_SEARCH_PATHS')
    append_variant_settings(settings, 'HEADER_SEARCH_PATHS', suffix, headers.map { |path| import_root + '/' + path })
    old_swift_flags = before.fetch('objects').fetch(config.uuid).fetch('buildSettings')['OTHER_SWIFT_FLAGS']
    # Preserve the exact CocoaPods-generated Debug spelling observed in the
    # authenticated app project; other string expressions remain inadmissible.
    if old_swift_flags == '$(inherited) -D EXPO_CONFIGURATION_' + config.name.upcase
      old_swift_flags = ['$(inherited)', '-D', 'EXPO_CONFIGURATION_' + config.name.upcase]
    end
    raise 'Unexpected original Swift flag shape' unless old_swift_flags.nil? || old_swift_flags.is_a?(Array) || old_swift_flags == '$(inherited)'
    old_swift_flags = ['$(inherited)'] if old_swift_flags.nil? || old_swift_flags == '$(inherited)'
    # Every module-map argument needs its own -Xcc; individual-token deduplication
    # would silently pass later arguments to the wrong compiler frontend.
    settings['OTHER_SWIFT_FLAGS' + suffix] = old_swift_flags.dup + maps.flat_map do |path|
      canonical = generated_maps.include?(path) ? path : import_root + '/' + path
      ['-Xcc', '-fmodule-map-file=' + canonical]
    end
  end
  search_paths.each { |key, directory| append_variant_settings(settings, key, suffix, [root + directory]) }
  # A repeated -framework flag is semantically significant. Preserve the exact
  # original linker tokens and append each complete original dependency pair.
  old_flags = before.fetch('objects').fetch(config.uuid).fetch('buildSettings')['OTHER_LDFLAGS']
  raise 'Unexpected original linker setting shape' unless old_flags.nil? || old_flags.is_a?(Array) || old_flags == '$(inherited)'
  old_flags = ['$(inherited)'] if old_flags.nil? || old_flags == '$(inherited)'
  settings['OTHER_LDFLAGS' + suffix] = old_flags.dup + names.flat_map do |name|
    executable = name.delete_suffix('.framework')
    if owned_source_products.include?(name)
      [root + '/Frameworks/' + name + '/' + executable]
    else
      ['-framework', executable]
    end
  end
  append_variant_settings(settings, 'LD_RUNPATH_SEARCH_PATHS', suffix, ['@executable_path/Frameworks'])
end
configure_sdk_variant(config, plan, before, shared)
release_variants.each_value do |variant|
  configure_sdk_variant(release_config, variant, before, shared, '[sdk=' + variant.fetch('platform') + '*]')
end
settings = config.build_settings

phase_name = '[Otzaria] Embed admitted original editor'
raise 'Refusing an existing SDK embed phase' if target.build_phases.any? { |phase| phase.respond_to?(:name) && phase.name == phase_name }
phase = target.new_shell_script_build_phase(phase_name)
phase.shell_path = '/bin/sh'
phase.show_env_vars_in_log = '0'
phase.always_out_of_date = '1'
receipt_relative = plan.fetch('evidence') + '/distribution-admission.json'
phase.input_paths = ['$(SRCROOT)/Scripts/CI/hq-original-editor-distribution.py', '$(SRCROOT)/' + receipt_relative]
phase.output_paths = []
phase.shell_script = <<~SCRIPT
  set -eu
  #{Shellwords.escape(plan.fetch('python'))} "$SRCROOT/Scripts/CI/hq-original-editor-distribution.py" embed \\
    --receipt #{Shellwords.escape(receipt_relative)} \\
    --receipt-sha256 #{Shellwords.escape(plan.fetch('receipt_sha256'))} \\
    --app "$TARGET_BUILD_DIR/$WRAPPER_NAME" \\
    --evidence #{Shellwords.escape(plan.fetch('evidence'))}
SCRIPT

unless release_variants.empty?
  routed = plan.fetch('build_routes')
  raise 'Unbound generated SDK route receipt' unless routed.fetch('sha256').match?(/\A[a-f0-9]{64}\z/) &&
    routed.fetch('path').match?(%r{\Abuild/[A-Za-z0-9_./+-]+\z}) && !routed.fetch('path').split('/').include?('..')
  phase.input_paths = ['$(SRCROOT)/Scripts/CI/original-editor-routed-embed.py', '$(SRCROOT)/' + routed.fetch('path')]
  phase.shell_script = <<~SCRIPT
    set -eu
    #{Shellwords.escape(plan.fetch('python'))} "$SRCROOT/Scripts/CI/original-editor-routed-embed.py" embed --routes #{Shellwords.escape(routed.fetch('path'))} --routes-sha256 #{Shellwords.escape(routed.fetch('sha256'))} --app "$TARGET_BUILD_DIR/$WRAPPER_NAME"
  SCRIPT
end

begin
  expected_settings = Marshal.load(Marshal.dump(settings))
  # Xcodeproj 1.28.1 serializes these two observed array settings as strings.
  # Preserve their exact tokens and compare the complete saved settings hash.
  serialized_array_setting_tokens = {}
  ['OTHER_SWIFT_FLAGS', 'SWIFT_INCLUDE_PATHS'].each do |key|
    value = expected_settings[key]
    next unless value.is_a?(Array)
    raise "Non-string token in serialized app setting: #{key}" unless value.all? { |token| token.is_a?(String) }
    serialized_array_setting_tokens[key] = value.dup
    expected_settings[key] = value.join(' ')
  end
  release_expected_settings = release_config ? Marshal.load(Marshal.dump(release_config.build_settings)) : nil
  Atomos.atomic_write(pod_projection_path) { |file| file.write(pod_projection_after) } if shared
  Atomos.atomic_write(release_pod_path) { |file| file.write(release_pod_after) } if release_pod_path
  project.save
  after = Xcodeproj::Plist.read_from_path(project_file)
  old_objects, new_objects = before.fetch('objects'), after.fetch('objects')
  raise 'SDK integration changed project metadata' unless before.reject { |key, _| key == 'objects' } == after.reject { |key, _| key == 'objects' }
  raise 'SDK integration added/dropped unrelated project objects' unless new_objects.keys.sort == ((old_objects.keys - removed_object_ids) + [phase.uuid]).sort
  old_objects.each do |id, value|
    next if ([target.uuid, config.uuid, release_config&.uuid, shared_framework_phase&.uuid] + removed_object_ids).include?(id)
    raise "SDK integration changed unrelated object #{id}" unless new_objects[id] == value
  end
  old_target, new_target = old_objects.fetch(target.uuid), new_objects.fetch(target.uuid)
  raise 'SDK integration changed app target identity or dependencies' unless old_target.reject { |key, _| ['buildPhases', *(shared ? ['packageProductDependencies'] : [])].include?(key) } == new_target.reject { |key, _| ['buildPhases', *(shared ? ['packageProductDependencies'] : [])].include?(key) }
  raise 'SDK embed did not follow all original app phases' unless new_target.fetch('buildPhases') == old_target.fetch('buildPhases') + [phase.uuid]
  old_config, new_config = old_objects.fetch(config.uuid), new_objects.fetch(config.uuid)
  raise 'SDK integration changed configuration identity' unless old_config.reject { |key, _| key == 'buildSettings' } == new_config.reject { |key, _| key == 'buildSettings' }
  raise 'SDK app settings were not retained exactly' unless new_config.fetch('buildSettings') == expected_settings
  if release_config
    old_release = old_objects.fetch(release_config.uuid)
    new_release = new_objects.fetch(release_config.uuid)
    raise 'Release configuration identity changed' unless old_release.reject { |key, _| key == 'buildSettings' } == new_release.reject { |key, _| key == 'buildSettings' }
    release_expected_settings.each do |key, value|
      next unless value.is_a?(Array) && key.match?(/\A(?:OTHER_SWIFT_FLAGS|SWIFT_INCLUDE_PATHS)(?:\[sdk=(?:iphoneos|iphonesimulator)\*\])?\z/)
      actual = new_release.fetch('buildSettings')[key]
      raise 'Release compiler tokens changed during serialization' unless actual == value || actual == value.join(' ')
      release_expected_settings[key] = actual
    end
    raise 'Release app settings changed unexpectedly' unless new_release.fetch('buildSettings') == release_expected_settings
    raise 'Release Pod link projection changed during save' unless File.binread(release_pod_path) == release_pod_after
  end
  if shared
    raise 'App removed a nonshared package capability' unless new_target.fetch('packageProductDependencies') == old_target.fetch('packageProductDependencies').reject { |id| shared_product_ids.include?(id) }
    old_links, new_links = old_objects.fetch(shared_framework_phase.uuid), new_objects.fetch(shared_framework_phase.uuid)
    raise 'App changed another framework link input' unless
      old_links.reject { |key, _| key == 'files' } == new_links.reject { |key, _| key == 'files' } &&
      new_links.fetch('files') == old_links.fetch('files').reject { |id| shared_build_file_ids.include?(id) }
    raise 'Generated Pod link route changed during project save' unless File.binread(pod_projection_path) == pod_projection_after
  end
  inverse = Marshal.load(Marshal.dump(after))
  inverse.fetch('objects').delete(phase.uuid)
  [target.uuid, config.uuid, release_config&.uuid, shared_framework_phase&.uuid, *removed_object_ids].compact.each do |id|
    inverse.fetch('objects')[id] = old_objects.fetch(id)
  end
  raise 'Complete original generated project inverse differs' unless inverse == before
  result = {
    'status' => 'APP_TARGET_ONLY_CONFIGURED', 'target' => target.name, 'configuration' => config.name,
    'target_uuid' => target.uuid, 'configuration_uuid' => config.uuid, 'phase_uuid' => phase.uuid,
    'xcodeproj_version' => Xcodeproj::VERSION, 'all_other_objects_unchanged' => true,
    'before_project_sha256' => Digest::SHA256.hexdigest(original_bytes),
    'after_project_sha256' => Digest::SHA256.file(project_file).hexdigest,
    'original_build_settings' => old_config.fetch('buildSettings'), 'app_build_settings' => expected_settings,
    'serialized_array_setting_tokens' => serialized_array_setting_tokens,
    'release_configuration_uuid' => release_config&.uuid, 'release_build_settings' => release_expected_settings,
    'release_platforms' => release_variants.values.map { |item| item.fetch('platform') }.sort,
    'generated_release_pod_configuration' => release_pod_path ? { 'path' => release_variants.fetch('release-simulator').fetch('shared_pod_link_route').fetch('path'), 'before_sha256' => Digest::SHA256.hexdigest(release_pod_before), 'after_sha256' => Digest::SHA256.hexdigest(release_pod_after), 'only_verified_shared_library_link_inputs_changed' => true } : nil,
    'global_xcconfig' => false, 'codesign_on_copy' => false, 'remove_headers_on_copy' => false,
    'whole_project_inverse_exact' => true,
    'shared_implementation_route' => shared,
    'reused_shared_product_ids' => shared_product_ids,
    'reused_shared_link_ids' => shared_build_file_ids,
    'preserved_shared_product_owners' => preserved_shared_product_owners,
    'actual_pod_source_membership' => pod_source_proof,
    'original_expo_static_ownership_by_variant' => variant_static_ownership,
    'generated_debug_pod_configuration' => shared ? {
      'path' => plan.fetch('shared_pod_link_route').fetch('path'),
      'before_sha256' => Digest::SHA256.hexdigest(pod_projection_before),
      'after_sha256' => Digest::SHA256.hexdigest(pod_projection_after),
      'only_verified_shared_library_link_inputs_changed' => true
    } : nil
  }
  File.write(receipt_file, JSON.pretty_generate(result) + "\n")
rescue Exception => error
  # Preserve the rejected generated project, then restore exactly the original
  # CocoaPods result. This occurs before any app build or simulator operation.
  begin
    File.binwrite(receipt_file + '.rejected-project.pbxproj', File.binread(project_file))
  ensure
    # Diagnostic retention failure must never bypass exact project restoration.
    Atomos.atomic_write(project_file) { |file| file.write(original_bytes) }
    Atomos.atomic_write(pod_projection_path) { |file| file.write(pod_projection_before) } if shared
    Atomos.atomic_write(release_pod_path) { |file| file.write(release_pod_before) } if release_pod_path
  end
  raise error
end
