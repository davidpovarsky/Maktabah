#!/usr/bin/env ruby
# Synthetic physical-file and admission controls for the real helper functions.
# They grant no Mach-O, SDK producer, native app, signing, or UI acceptance.
require 'json'
require 'digest'
require 'tmpdir'
require 'fileutils'

helper = ARGV.fetch(0, File.join(__dir__, 'hq-original-editor-app-target.rb'))
source = File.read(helper)
first = source.index("def comparable_pod_sources(route)\n") or raise 'Missing original source comparator'
last = source.index("\nrelease_variants = plan.fetch('release_variants', {})", first) or raise 'Missing helper boundary'
eval(source[first...last], TOPLEVEL_BINDING, helper, source[0...first].count("\n") + 1)
guard_start = source.index("  sim_route = release_variants.fetch('release-simulator')") or raise 'Missing original Release comparison'
guard_end = source.index("  path = 'Pods/Target Support Files/Pods-Maktabah-iOS/Pods-Maktabah-iOS.release.xcconfig'", guard_start) or raise 'Missing Release comparison boundary'
RELEASE_COMPARISON = source[guard_start...guard_end]
HELPER_PATH = helper
ASSET_ACCESSOR = '_$s9ExpoAsset0B6ModuleCMa'

class ProjectionFixture
  attr_reader :root, :variants
  def initialize(root)
    root = @root = File.realpath(root)
    @variants = {}
    [['debug-simulator', 'Debug', 'iphonesimulator'],
     ['release-simulator', 'Release', 'iphonesimulator'],
     ['release-device', 'Release', 'iphoneos']].each do |name, configuration, platform|
      distribution = 'build/' + name + '/distribution'
      admission_path = 'Scripts/CI/' + name + '.json'
      input = {'configuration' => configuration, 'platform' => platform, 'source_sha' => '1' * 40,
               'distribution_root' => distribution}
      save(admission_path, JSON.pretty_generate(input))
      framework_records = {}
      {'ownerBinary' => 'AnytypeOriginalEditor', 'staticBinary' => 'ExpoAsset'}.each do |key, product|
        relative = distribution + '/Frameworks/' + product + '.framework/' + product
        save(relative, "EXPLICIT NON-MACH-O FIXTURE #{name} #{product}\n")
        path = File.join(root, relative)
        framework_records[key] = {'path' => path, 'bytes' => File.size(path), 'sha256' => Digest::SHA256.file(path).hexdigest}
      end
      proof = {'schema' => 'otzaria.original-expo-static-owner/1', 'module' => 'ExpoAsset',
               'platform' => platform, 'owner' => 'AnytypeOriginalEditor.framework',
               'admissionPath' => admission_path, 'admissionSHA256' => Digest::SHA256.file(File.join(root, admission_path)).hexdigest,
               'publicSymbols' => [ASSET_ACCESSOR], 'nativeBuildAcceptance' => false}.merge(framework_records)
      route = {'path' => 'Pods/Target Support Files/Pods-Maktabah-iOS/Pods-Maktabah-iOS.' + configuration.downcase + '.xcconfig',
               'before_sha256' => (configuration == 'Debug' ? '2' : '3') * 64,
               'after_sha256' => (configuration == 'Debug' ? '4' : '5') * 64,
               'before_line' => "OTHER_LDFLAGS = $(inherited) -l\"nanopb\" -framework \"ExpoAsset\"\n",
               'after_line' => "OTHER_LDFLAGS = $(inherited)\n",
               'swift_before_line' => "OTHER_SWIFT_FLAGS = $(inherited)\n",
               'swift_after_line' => "OTHER_SWIFT_FLAGS = $(inherited) -Xfrontend -disable-autolink-framework -Xfrontend ExpoAsset\n",
               'swift_autolink_frameworks_disabled' => ['ExpoAsset'],
               'other_linker_inputs_unchanged' => true, 'shared_pod_libraries' => ['nanopb'],
               'pod_source_contracts' => {'nanopb' => {'revision' => '6' * 40, 'roots' => ['src'],
                 'files' => {'src/pb.c' => {'bytes' => 7, 'sha256' => '7' * 64}},
                 'git_object_resolution' => {'retained_objects' => '/original/' + name}}},
               'original_expo_static_ownership' => proof}
      @variants[name] = {'target' => 'Maktabah-iOS', 'bundle' => 'fixture.not.product',
                        'configuration' => configuration, 'platform' => platform, 'source_sha' => '1' * 40,
                        'distribution_root' => distribution, 'evidence' => 'build/evidence/' + name,
                        'dynamic_frameworks' => ['AnytypeOriginalEditor.framework'], 'shared_pod_link_route' => route}
      seal(name)
    end
  end

  def save(relative, value)
    path = File.join(root, relative)
    FileUtils.mkdir_p(File.dirname(path))
    File.binwrite(path, value)
  end

  def proof(name = 'release-device')
    variants.fetch(name).fetch('shared_pod_link_route').fetch('original_expo_static_ownership')
  end

  def receipt_path(name = 'release-device')
    File.join(root, variants.fetch(name).fetch('evidence'), 'distribution-admission.json')
  end

  def seal(name = 'release-device')
    variant = variants.fetch(name)
    proof = proof(name)
    receipt = {'schema' => (variant.fetch('configuration') == 'Release' ? 'otzaria.original-editor.production-admission/1' : 3), 'source_sha' => variant.fetch('source_sha'),
               'distribution_root' => variant.fetch('distribution_root'),
               'dynamic_frameworks' => variant.fetch('dynamic_frameworks'),
               'admission_path' => 'Scripts/CI/' + name + '.json',
               'admission_sha256' => Digest::SHA256.file(File.join(root, 'Scripts/CI/' + name + '.json')).hexdigest,
               'shared_pod_link_route' => variant.fetch('shared_pod_link_route'),
               'shared_host_sources' => {'original_expo_static_ownership' => proof}}
    save(variant.fetch('evidence') + '/distribution-admission.json', JSON.pretty_generate(receipt))
    variant['receipt_sha256'] = Digest::SHA256.file(receipt_path(name)).hexdigest
  end

  def compare
    plan = variants.fetch('debug-simulator')
    release_variants = variants.reject { |name, _| name == 'debug-simulator' }
    variant_pod_projections = variants.transform_values { |variant| comparable_pod_projection(variant, root, true) }
    eval(RELEASE_COMPARISON, binding, HELPER_PATH)
    variant_pod_projections
  end
end

results = []
run_case = lambda do |name, refusal = nil, &body|
  Dir.mktmpdir('otz-pod-projection-control-') do |root|
    fixture = ProjectionFixture.new(root)
    observed_error = nil
    begin
      body.call(fixture)
    rescue StandardError => error
      observed_error = error
    end
    # Classify outside the operation's rescue: a harness-generated missing-
    # refusal error must never satisfy the expected production exception.
    if refusal
      if observed_error && observed_error.message.match?(refusal)
        results << {'name' => name, 'status' => 'PASS', 'observed_refusal' => observed_error.message}
      else
        results << {'name' => name, 'status' => 'FAIL',
                    'error' => observed_error ? observed_error.message : 'Expected refusal but operation returned normally',
                    'actual_exception' => !observed_error.nil?, 'expected_refusal' => refusal.inspect}
      end
    elsif observed_error
      results << {'name' => name, 'status' => 'FAIL', 'error' => observed_error.message,
                  'backtrace' => observed_error.backtrace.first(4)}
    else
      results << {'name' => name, 'status' => 'PASS'}
    end
  end
end

run_case.call('harness_self_check_missing_required_refusal', /intentional absent refusal/) { |_fixture| nil }
harness_self_check = results.pop
raise 'Refusal harness falsely accepted a returning operation' unless
  harness_self_check.fetch('status') == 'FAIL' && harness_self_check.fetch('actual_exception') == false

run_case.call('three_distinct_physical_variants_share_only_invariant_projection') do |f|
  before = Dir.glob(File.join(f.root, '**', '*')).select { |p| File.file?(p) }.to_h { |p| [p, Digest::SHA256.file(p).hexdigest] }
  compared = f.compare
  raise 'Release invariants differ' unless compared['release-device'] == compared['release-simulator']
  after = before.keys.to_h { |p| [p, Digest::SHA256.file(p).hexdigest] }
  raise 'Read-only proof changed an input' unless before == after
end
run_case.call('legacy_without_static_ownership_retains_exact_projection') do |f|
  variant = Marshal.load(Marshal.dump(f.variants['debug-simulator']))
  variant['shared_pod_link_route'].delete('original_expo_static_ownership')
  expected = variant['shared_pod_link_route'].reject { |key, _| key == 'pod_source_contracts' }
  raise 'Legacy projection changed' unless comparable_pod_projection(variant, f.root, false) == expected
end
run_case.call('active_podfile_cannot_omit_owner', /Missing original static ownership/) do |f|
  f.variants['release-device']['shared_pod_link_route'].delete('original_expo_static_ownership'); f.compare
end
run_case.call('device_cannot_borrow_simulator_proof', /not bound to this variant receipt/) do |f|
  f.variants['release-device']['shared_pod_link_route']['original_expo_static_ownership'] = f.proof('release-simulator'); f.compare
end
run_case.call('receipt_digest_is_rechecked', /admission receipt changed/) do |f|
  File.open(f.receipt_path, 'a') { |file| file.write("\n") }; f.compare
end
run_case.call('source_admission_digest_is_rechecked', /admission source changed/) do |f|
  File.open(File.join(f.root, f.proof['admissionPath']), 'a') { |file| file.write("\n") }; f.compare
end
[
  ['unknown_schema', 'schema', 'otzaria.unreviewed/1', /Invalid original static ownership/],
  ['different_module', 'module', 'AnotherAsset', /Invalid original static ownership/],
  ['different_owner', 'owner', 'Different.framework', /Invalid original static ownership/],
  ['false_native_acceptance', 'nativeBuildAcceptance', true, /Invalid original static ownership/],
  ['wrong_platform_resealed', 'platform', 'iphonesimulator', /borrowed another configuration or platform/],
  ['wrong_admission_path_resealed', 'admissionPath', 'Scripts/CI/release-simulator.json', /borrowed another configuration or platform/],
  ['wrong_admission_hash_resealed', 'admissionSHA256', '0' * 64, /borrowed another configuration or platform/],
  ['missing_public_accessor', 'publicSymbols', ['_$s9ExpoAssetOther'], /Invalid original static Asset ABI/],
  ['duplicate_public_symbol', 'publicSymbols', [ASSET_ACCESSOR, ASSET_ACCESSOR], /Invalid original static Asset ABI/],
  ['unexpected_proof_field', 'unreviewed', 'ignored?', /Invalid original static ownership/]
].each do |name, key, value, refusal|
  run_case.call(name, refusal) { |f| f.proof[key] = value; f.seal; f.compare }
end
['ownerBinary', 'staticBinary'].each do |field|
  run_case.call(field + '_physical_bytes_changed', /binary witness changed/) do |f|
    File.open(f.proof[field]['path'], 'a') { |file| file.write('changed') }; f.compare
  end
  {'path' => '/not/the/selected/variant', 'bytes' => 1, 'sha256' => '0' * 64}.each do |key, value|
    run_case.call(field + '_' + key + '_witness_resealed', /binary witness changed/) do |f|
      f.proof[field][key] = value; f.seal; f.compare
    end
  end
end
run_case.call('dynamic_list_cannot_duplicate_static_asset', /static framework ownership changed/) do |f|
  f.variants['release-device']['dynamic_frameworks'] << 'ExpoAsset.framework'; f.seal; f.compare
end
run_case.call('unsafe_evidence_path', /Unsafe original static ownership variant path/) do |f|
  f.variants['release-device']['evidence'] = 'build/../escape'; f.compare
end
run_case.call('admission_receipt_host_proof_cannot_diverge', /not bound to this variant receipt/) do |f|
  receipt = JSON.parse(File.read(f.receipt_path))
  receipt['shared_host_sources']['original_expo_static_ownership']['platform'] = 'iphonesimulator'
  File.write(f.receipt_path, JSON.pretty_generate(receipt))
  f.variants['release-device']['receipt_sha256'] = Digest::SHA256.file(f.receipt_path).hexdigest
  f.compare
end
run_case.call('same_platform_wrong_configuration_resealed', /borrowed another configuration or platform/) do |f|
  path = File.join(f.root, f.proof['admissionPath'])
  input = JSON.parse(File.read(path)); input['configuration'] = 'Debug'
  File.write(path, JSON.pretty_generate(input))
  f.proof['admissionSHA256'] = Digest::SHA256.file(path).hexdigest; f.seal; f.compare
end
{
  'common_link_before' => lambda { |r| r['before_line'] += ' -lOther' },
  'common_link_after' => lambda { |r| r['after_line'] += ' -lOther' },
  'common_link_digest' => lambda { |r| r['after_sha256'] = '0' * 64 },
  'common_swift_projection' => lambda { |r| r['swift_after_line'] += ' -DUNREVIEWED' },
  'common_library_membership' => lambda { |r| r['shared_pod_libraries'] << 'AnotherPod' },
  'common_source_revision' => lambda { |r| r['pod_source_contracts']['nanopb']['revision'] = '0' * 40 },
  'common_source_hash' => lambda { |r| r['pod_source_contracts']['nanopb']['files']['src/pb.c']['sha256'] = '0' * 64 },
  'common_source_root' => lambda { |r| r['pod_source_contracts']['nanopb']['roots'] << 'extra' },
  'common_unknown_projection_field' => lambda { |r| r['unreviewedProjection'] = true },
  'common_original_public_abi' => lambda { |r| r['original_expo_static_ownership']['publicSymbols'] << '_$s9ExpoAssetZZZ' }
}.each do |name, mutate|
  run_case.call(name, /Release platforms do not share exact Pod sources\/link projection/) do |f|
    mutate.call(f.variants['release-device']['shared_pod_link_route']); f.seal; f.compare
  end
end

['debug-simulator', 'release-device'].each do |name|
  run_case.call(name + '_cannot_borrow_other_admission_schema', /not bound to this variant receipt/) do |f|
    path = f.receipt_path(name)
    receipt = JSON.parse(File.read(path))
    receipt['schema'] = name == 'debug-simulator' ? 'otzaria.original-editor.production-admission/1' : 3
    File.write(path, JSON.pretty_generate(receipt))
    f.variants[name]['receipt_sha256'] = Digest::SHA256.file(path).hexdigest
    f.compare
  end
end

puts JSON.pretty_generate({'scope' => 'SYNTHETIC_ADMISSION_AND_PHYSICAL_FILE_CONTROLS_ONLY',
                          'helper_sha256' => Digest::SHA256.file(helper).hexdigest,
                          'refusal_harness_self_check' => {'status' => 'PASS', 'intentional_negative' => harness_self_check},
                          'cases' => results, 'passed' => results.count { |r| r['status'] == 'PASS' },
                          'failed' => results.count { |r| r['status'] != 'PASS' }})
exit(results.all? { |r| r['status'] == 'PASS' } ? 0 : 1)
