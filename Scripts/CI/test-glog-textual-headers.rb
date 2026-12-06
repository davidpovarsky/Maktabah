#!/usr/bin/env ruby
# Focused original-CocoaPods generator controls; no app/runtime acceptance.
require 'cocoapods'
require 'json'
require 'pathname'
require 'fileutils'
require 'tmpdir'
require 'digest'

input = Pathname.new(ARGV.fetch(0)).realpath
output = Pathname.new(ARGV.fetch(1)).realpath
helper = Pathname.new(ARGV.fetch(2)).realpath
Sandbox = Struct.new(:root) do
  def pod_dir(name); root.join(name); end
end
Target = Struct.new(:root_spec, :sandbox, :product_module_name, :framework, :umbrella_header_path) do
  def build_as_framework?; framework; end
end
def target(root)
  spec = Pod::Specification.from_file(root.join('Pods/Local Podspecs/glog.podspec.json'))
  Target.new(spec, Sandbox.new(root.join('Pods')), 'glog', false,
             root.join('Pods/Target Support Files/glog/glog-umbrella.h'))
end
original_initializer = Pod::Generator::ModuleMap.instance_method(:initialize)
original_target = target(input)
original = Pod::Generator::ModuleMap.new(original_target).generate
raise 'Original CocoaPods map differs from captured HQ09 map' unless
  original == input.join('Pods/Target Support Files/glog/glog.modulemap').binread
require helper.to_s

results = []
check = lambda do |name, &body|
  begin
    body.call
    results << { name: name, status: 'PASS' }
  rescue Exception => e
    results << { name: name, status: 'FAIL', error: "#{e.class}: #{e.message}" }
  end
end
raise_unless = lambda { |value, reason| raise reason unless value }
candidate = Pod::Generator::ModuleMap.new(original_target).generate
expected = original.sub('  umbrella header "glog-umbrella.h"',
  "  umbrella header \"glog-umbrella.h\"\n  textual header \"glog/log_severity.h\"\n  textual header \"glog/vlog_is_on.h\"")
check.call('exact_original_generator_two_textual_headers_only') {
  raise_unless.call(candidate == expected, 'Non-textual map byte changed')
}
check.call('all_original_umbrella_exports_and_inference_preserved') {
  raise_unless.call(candidate.lines.reject { |l| l.include?('  textual header ') }.join == original,
                    'Original map was weakened')
}
check.call('original_dependency_headers_unchanged') {
  MaktabahGlogTextualHeaders::HEADERS.each { |name, sha|
    raise_unless.call(Digest::SHA256.file(input.join('Pods/glog/src/glog', name)).hexdigest == sha, name)
  }
}
check.call('other_pod_generation_unchanged') {
  t = target(input)
  t.root_spec.name = 'OtherPod'
  t.product_module_name = 'OtherPod'
  plain = Pod::Generator::ModuleMap.allocate
  original_initializer.bind(plain).call(t)
  raise_unless.call(Pod::Generator::ModuleMap.new(t).generate == plain.generate, 'Other Pod changed')
}
check.call('repeat_generation_has_no_duplicate_entries') {
  3.times { raise_unless.call(Pod::Generator::ModuleMap.new(original_target).generate == candidate, 'Duplicate') }
}
negative = lambda do |name, mutation|
  check.call(name) {
    Dir.mktmpdir('glog-control-', output.to_s) do |temporary|
      root = Pathname.new(temporary).realpath
      FileUtils.cp_r(input.children.map(&:to_s), root)
      t = target(root)
      mutation.call(root, t)
      failed = false
      begin
        Pod::Generator::ModuleMap.new(t).generate
      rescue RuntimeError => e
        failed = e.message.start_with?('Original glog module-map input changed:')
      end
      raise 'Changed input was admitted' unless failed
    end
  }
end
negative.call('wrong_glog_version_rejected', ->(_r,t) { t.root_spec.version = '0.3.6' })
negative.call('wrong_git_pin_rejected', ->(_r,t) { t.root_spec.source = {git: 'https://github.com/google/glog.git', tag: 'v0.4.0'} })
negative.call('wrong_remote_rejected', ->(_r,t) { t.root_spec.source = {git: 'https://example.invalid/glog.git', tag: 'v0.3.5'} })
negative.call('framework_context_rejected', ->(_r,t) { t.framework = true })
negative.call('wrong_module_name_rejected', ->(_r,t) { t.product_module_name = 'glogOther' })
negative.call('changed_header_declaration_rejected', ->(_r,t) { t.root_spec.header_dir = 'other' })
negative.call('changed_source_glob_rejected', ->(_r,t) { t.root_spec.source_files = ['src/**/*.h'] })
MaktabahGlogTextualHeaders::HEADERS.each_key do |name|
  negative.call("changed_#{name}_rejected", ->(r,_t) { r.join('Pods/glog/src/glog',name).open('ab') { |f| f.write("\n") } })
end
negative.call('missing_textual_header_rejected', ->(r,_t) { r.join('Pods/glog/src/glog/log_severity.h').unlink })
negative.call('extra_public_header_rejected', ->(r,_t) { r.join('Pods/glog/src/glog/new.h').write("// drift\n") })
negative.call('aliased_header_rejected', ->(r,_t) {
  p=r.join('Pods/glog/src/glog/log_severity.h'); q=p.sub_ext('.retained');p.rename(q);p.make_symlink(q.basename)
})
negative.call('aliased_pod_root_rejected', ->(r,_t) {
  p=r.join('Pods/glog');q=r.join('Pods/glog-retained');p.rename(q);p.make_symlink(q.basename)
})
MaktabahGlogTextualHeaders::PRODUCERS.each_key do |name|
  negative.call("changed_#{File.basename(name)}_producer_rejected", ->(r,_t) {
    r.join('Vendor/SefariaMobile/Upstream/node_modules/react-native',name).open('ab') { |f| f.write("\n") }
  })
end
output.join('original.modulemap').binwrite(original)
output.join('candidate.modulemap').binwrite(candidate)
result = {
  scope: 'FOCUSED_ORIGINAL_COCOAPODS_GENERATOR_ONLY', original_cocoapods: Pod::VERSION,
  helper_sha256: Digest::SHA256.file(helper).hexdigest,
  original_map_sha256: Digest::SHA256.hexdigest(original),
  candidate_map_sha256: Digest::SHA256.hexdigest(candidate),
  controls: results, passed: results.count { |x| x[:status] == 'PASS' },
  failed: results.count { |x| x[:status] != 'PASS' }, app_acceptance: false, binary_ownership_acceptance: false
}
output.join('GENERATOR-RESULT.json').write(JSON.pretty_generate(result)+"\n")
puts JSON.generate(result)
exit(result[:failed] == 0 ? 0 : 1)
