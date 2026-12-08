# Downstream composition of original native binary Pods. The original CocoaPods
# generators, link/dependency maps and Expo scripts remain authoritative.
require 'digest'
require 'json'
require 'pathname'
require 'shellwords'
require 'cocoapods'
require 'cocoapods/generator/dummy_source'
require 'cocoapods/generator/embed_frameworks_script'
require 'cocoapods/installer/xcode/pods_project_generator/aggregate_target_installer'
require 'cocoapods/installer/user_project_integrator/target_integrator'

module MaktabahOriginalExpoPodProjection
  EXPO_BINARY_PODS = %w[ExpoModulesCore ExpoModulesJSI ExpoModulesWorklets ExpoBrownfield ExpoAsset].freeze
  REQUIRED_EXPO_BINARY_PODS = %w[ExpoModulesCore ExpoModulesJSI ExpoModulesWorklets].freeze
  SDK_DYNAMIC_FRAMEWORKS = %w[
    ExpoModulesCore ExpoModulesJSI ExpoModulesWorklets ExpoBrownfield
    React ReactNativeDependencies hermesvm
  ].freeze
  DEFINITIONS = 'GCC_PREPROCESSOR_DEFINITIONS'.freeze
  OWNER_IVAR = :@maktabah_original_sdk_embed_owner

  module_function

  def require!(condition, message)
    raise "Original Expo Pod projection: #{message}" unless condition
  end

  def tokens(value)
    Array(value).flat_map { |item| Shellwords.split(item.to_s) }
  end

  def resolved_definitions(target, configuration)
    value = target.resolved_build_setting(DEFINITIONS, true).fetch(configuration)
    result = tokens(value)
    require!(result.none? { |item| item.include?('$(') || item.include?('$' + '{') },
             "Unresolved compiler definitions on #{target.name}/#{configuration}")
    result
  end

  # A precompiled dependency may use its true Release implementation in a Debug
  # application. Only its generated binary-wrapper target receives the Release
  # selector. Do not mutate PodTarget.user_build_configurations: scoped targets
  # can share that Hash, and the project-level Debug configuration adds DEBUG=1.
  def install_release_flavor!(installer)
    selected = installer.pod_targets.select { |pod| EXPO_BINARY_PODS.include?(pod.pod_name) }
    require!((REQUIRED_EXPO_BINARY_PODS - selected.map(&:pod_name)).empty?,
             'The three original autolinked Expo binary Pods are required')
    project_before = Marshal.load(Marshal.dump(installer.pods_project.build_configurations.map(&:build_settings)))
    selected_names = selected.map(&:label)
    unselected_before = installer.pods_project.targets.reject { |target| selected_names.include?(target.name) }
      .to_h { |target| [target.uuid, Marshal.load(Marshal.dump(target.build_configurations.map(&:build_settings)))] }
    records = selected.map do |pod|
      require!(pod.library_specs.all? { |spec| spec.root.name == pod.pod_name },
               "Mixed implementation Pod target #{pod.label}")
      actual_sources = pod.file_accessors.flat_map(&:source_files).uniq
        .reject { |path| %w[.h .hh .hpp .hxx .inc .inl].include?(Pathname.new(path).extname) }
      require!(actual_sources.empty?, "Source implementation cannot use a binary flavor selector: #{pod.label}")
      frameworks = pod.file_accessors.flat_map(&:vendored_frameworks).uniq
      require!(frameworks.any? { |path| Pathname.new(path).basename.to_s == "#{pod.pod_name}.xcframework" },
               "Missing original vendored XCFramework for #{pod.label}")
      native = installer.pods_project.targets.find { |target| target.name == pod.label }
      require!(native, "Missing original generated binary wrapper #{pod.label}")
      case native
      when Xcodeproj::Project::Object::PBXAggregateTarget
        # CocoaPods creates this original placeholder for source-free vendored
        # products. Its copy/configuration scripts still need the real flavor.
        require!(!pod.should_build? &&
                 native.build_phases.none? { |phase| phase.isa == 'PBXSourcesBuildPhase' },
                 "Compiled implementation cannot use an aggregate binary wrapper #{pod.label}")
      when Xcodeproj::Project::Object::PBXNativeTarget
        original_dummy = Pod::Generator::DummySource.new(pod.label).generate
        native.source_build_phase.files_references.each do |reference|
          path = reference.real_path
          require!(path.basename.to_s == "#{pod.label}-dummy.m" && path.file? &&
                   path.read == original_dummy,
                   "Unexpected compiled implementation in binary wrapper #{pod.label}")
        end
      else
        require!(false, "Unrecognized original generated binary wrapper #{pod.label}")
      end
      require!(native.build_configurations.any? { |config| config.name == 'Release' },
               "Missing actual Release configuration for #{pod.label}")
      release = resolved_definitions(native, 'Release')
      require!(release.none? { |definition| definition.match?(/\ADEBUG(?:=|\z)/) },
               "Release selector unexpectedly enables Debug for #{pod.label}")
      before = native.build_configurations.to_h { |config| [config.name, resolved_definitions(native, config.name)] }
      # Fully resolve the target's own original Release definitions. Omitting
      # $(inherited) here prevents the parent Debug project's DEBUG=1 from leaking
      # into Expo's original configuration-selection shell script.
      native.build_configurations.each { |config| config.build_settings[DEFINITIONS] = release.dup }
      after = native.build_configurations.to_h { |config| [config.name, resolved_definitions(native, config.name)] }
      require!(after.values.all? { |value| value == release },
               "Effective binary selector still inherits Debug for #{pod.label}")
      { 'pod' => pod.pod_name, 'target' => pod.label, 'actualNativeConfiguration' => 'Release',
        'beforeDefinitions' => before, 'afterDefinitions' => after }
    end
    require!(installer.pods_project.build_configurations.map(&:build_settings) == project_before,
             'Project compiler settings changed')
    unselected_before.each do |uuid, settings|
      target = installer.pods_project.targets.find { |item| item.uuid == uuid }
      require!(target && target.build_configurations.map(&:build_settings) == settings,
               'A source Pod or application/test configuration changed')
    end
    records
  end

  def framework_name(value)
    path = value.respond_to?(:source_path) ? value.source_path : value.path
    basename = Pathname.new(path).basename.to_s
    require!(basename.end_with?('.framework', '.xcframework'), 'Unrecognized original framework path')
    basename.sub(/\.(?:xcframework|framework)\z/, '')
  end

  # Called only after the original SDK admission has authenticated all selected
  # distributions and the original normalized Hanlin catalog has proved the same
  # complete framework bytes. The caller retains that source-bound proof.
  def register_embed_owner!(aggregate, proof)
    require!(aggregate.label == 'Pods-Maktabah-iOS' &&
             aggregate.user_targets.map(&:name) == ['Maktabah-iOS'],
             'The shared original SDK embedding owner must be the main iOS host')
    require!(proof.fetch('ownerTarget') == 'Maktabah-iOS' &&
             proof.fetch('frameworks').sort == SDK_DYNAMIC_FRAMEWORKS.sort &&
             proof.fetch('actualNativeConfiguration') == 'Release',
             'Incomplete original SDK native ownership selection')
    require!(proof.fetch('sdkAdmissionSHA256').match?(/\A[a-f0-9]{64}\z/) &&
             proof.fetch('normalizedCatalogSHA256').match?(/\A[a-f0-9]{64}\z/) &&
             proof.fetch('wholeNormalizedInventoryEqual') == true,
             'Actual admitted SDK/catalog equality is required before delegation')
    require!(!aggregate.instance_variable_defined?(OWNER_IVAR) ||
             aggregate.instance_variable_get(OWNER_IVAR) == proof,
             'Conflicting original embed-owner projection')
    aggregate.instance_variable_set(OWNER_IVAR, Marshal.load(Marshal.dump(proof)).freeze)
    projected_embed_target(aggregate)
    true
  end

  # Only the two original embedding generators see this detached projection.
  # Original aggregate maps remain intact for link flags, headers, dependencies,
  # per-Pod Copy XCFrameworks phases, extension inheritance and resources.
  def projected_embed_target(target)
    return nil unless target.instance_variable_defined?(OWNER_IVAR)
    proof = target.instance_variable_get(OWNER_IVAR)
    owners = proof.fetch('frameworks')
    before_frameworks = target.framework_paths_by_config
    before_xcframeworks = target.xcframeworks_by_config
    seen = {}
    filtered = [before_frameworks, before_xcframeworks].map do |mapping|
      mapping.to_h do |configuration, values|
        removed, retained = values.partition { |value| owners.include?(framework_name(value)) }
        (seen[configuration] ||= []).concat(removed.map { |value| framework_name(value) })
        [configuration, retained]
      end
    end
    require!(!seen.empty? && seen.values.all? { |names| !names.empty? } &&
             seen.values.map { |names| names.uniq.sort }.uniq.size == 1,
             'Actual shared framework membership must agree across original configurations')
    copy = target.dup
    copy.define_singleton_method(:framework_paths_by_config) { filtered[0] }
    copy.define_singleton_method(:xcframeworks_by_config) { filtered[1] }
    copy
  end

  module OriginalEmbedScript
    def create_embed_frameworks_script
      original = @target
      projected = MaktabahOriginalExpoPodProjection.projected_embed_target(original)
      @target = projected if projected
      super
    ensure
      @target = original
    end
  end

  module OriginalEmbedFileLists
    def add_embed_frameworks_script_phase
      original = @target
      projected = MaktabahOriginalExpoPodProjection.projected_embed_target(original)
      @target = projected if projected
      super
    ensure
      @target = original
    end
  end

  def install_original_generator_hooks!
    Pod::Installer::Xcode::PodsProjectGenerator::AggregateTargetInstaller.prepend(OriginalEmbedScript)
    Pod::Installer::UserProjectIntegrator::TargetIntegrator.prepend(OriginalEmbedFileLists)
  end
end
