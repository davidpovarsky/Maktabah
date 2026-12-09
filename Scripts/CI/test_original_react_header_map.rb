#!/usr/bin/env ruby
# Run against genuine admitted headers in private APFS clones.
require 'json'
require 'pathname'
require 'tmpdir'
require 'fileutils'
require 'digest'
require 'cocoapods'
require ARGV.fetch(0)
require_relative 'original-expo-pods'

proof_source = JSON.parse(File.read(ARGV.fetch(1)))
header_source = Pathname.new(ARGV.fetch(2)).realpath
output = Pathname.new(ARGV.fetch(3))
FileUtils.mkdir_p(output)
results = []

class ExpectedRefusalMissing < StandardError; end

def refuses(fragment)
  caught = nil
  begin
    yield
  rescue StandardError => error
    caught = error
  end
  raise ExpectedRefusalMissing, 'Expected refusal did not occur' if caught.nil?
  raise "Unexpected refusal: #{caught.message}" unless caught.message.include?(fragment)
end

checks = {
  'exact projection and post-install verification' => lambda do |installer, proof, headers, source|
    MaktabahOriginalExpoPods.project_react_header_map!(installer, proof)
    MaktabahOriginalExpoPods.project_react_header_map!(installer, proof, verify_only: true)
    raise 'Original bytes differ' unless headers.join('module.modulemap').binread == source.binread
  end,
  'idempotence preserves inode and mtime' => lambda do |installer, proof, headers, _source|
    MaktabahOriginalExpoPods.project_react_header_map!(installer, proof)
    path = headers.join('module.modulemap')
    before = [path.stat.ino, path.stat.mtime.to_r, path.binread]
    MaktabahOriginalExpoPods.project_react_header_map!(installer, proof)
    raise 'Projection was rewritten' unless before == [path.stat.ino, path.stat.mtime.to_r, path.binread]
  end,
  'post-install refuses absent map' => lambda do |installer, proof, _headers, _source|
    refuses('headers or module map differ') do
      MaktabahOriginalExpoPods.project_react_header_map!(installer, proof, verify_only: true)
    end
  end,
  'changed staged bytes' => lambda do |installer, proof, _headers, source|
    source.open('a') { |file| file.write("\n") }
    refuses('module map changed') { MaktabahOriginalExpoPods.project_react_header_map!(installer, proof) }
  end,
  'changed staged checksum' => lambda do |installer, proof, _headers, _source|
    proof['stagedModulemap']['sha256'] = '0' * 64
    refuses('module map changed') { MaktabahOriginalExpoPods.project_react_header_map!(installer, proof) }
  end,
  'another slice map' => lambda do |installer, proof, _headers, _source|
    proof['slices'].first['sha256'] = '0' * 64
    refuses('both original slices') { MaktabahOriginalExpoPods.project_react_header_map!(installer, proof) }
  end,
  'unknown schema' => lambda do |installer, proof, _headers, _source|
    proof['schema'] = 'unknown'
    refuses('Unreviewed') { MaktabahOriginalExpoPods.project_react_header_map!(installer, proof) }
  end,
  'modified qualified framework claim' => lambda do |installer, proof, _headers, _source|
    proof['qualifiedFrameworkModified'] = true
    refuses('Unreviewed') { MaktabahOriginalExpoPods.project_react_header_map!(installer, proof) }
  end,
  'extra flattened header' => lambda do |installer, proof, headers, _source|
    headers.join('unexpected.h').write('not original')
    refuses('headers or module map differ') { MaktabahOriginalExpoPods.project_react_header_map!(installer, proof) }
  end,
  'changed original flattened header' => lambda do |installer, proof, headers, _source|
    name = proof.fetch('headersInventory').find { |_key, item| item.key?('sha256') }.first
    path = headers.join(name)
    path.unlink # Replace only this disposable clone's read-only original leaf.
    path.write('not original')
    refuses('headers or module map differ') { MaktabahOriginalExpoPods.project_react_header_map!(installer, proof) }
  end,
  'foreign existing map is never overwritten' => lambda do |installer, proof, headers, _source|
    path = headers.join('module.modulemap')
    path.write('foreign map')
    refuses('headers or module map differ') { MaktabahOriginalExpoPods.project_react_header_map!(installer, proof) }
    raise 'Foreign map overwritten' unless path.read == 'foreign map'
  end,
  'post-install map drift refuses' => lambda do |installer, proof, headers, _source|
    MaktabahOriginalExpoPods.project_react_header_map!(installer, proof)
    headers.join('module.modulemap').write('changed')
    refuses('headers or module map differ') do
      MaktabahOriginalExpoPods.project_react_header_map!(installer, proof, verify_only: true)
    end
  end,
  'staged symlink refuses' => lambda do |installer, proof, _headers, source|
    destination = source.sub_ext('.original')
    source.rename(destination)
    source.make_symlink(destination)
    refuses('module map changed') { MaktabahOriginalExpoPods.project_react_header_map!(installer, proof) }
  end,
  'flattened header symlink refuses' => lambda do |installer, proof, headers, _source|
    destination = headers.parent.join('outside')
    headers.rename(destination)
    headers.make_symlink(destination)
    refuses('missing or foreign') { MaktabahOriginalExpoPods.project_react_header_map!(installer, proof) }
  end,
  'proof cannot substitute an SDK map owner' => lambda do |installer, proof, _headers, _source|
    proof['headersInventory']['module.modulemap'] = { 'bytes' => 0, 'sha256' => '0' * 64 }
    refuses('already owns another map') { MaktabahOriginalExpoPods.project_react_header_map!(installer, proof) }
  end
}

checks.each do |name, check|
  Dir.mktmpdir('react-map-', output.to_s) do |directory|
    sandbox = Pod::Sandbox.new(Pathname.new(directory).join('Pods'))
    headers = sandbox.pod_dir('React-Core-prebuilt').join('Headers')
    FileUtils.mkdir_p(headers.parent)
    raise 'Private header clone failed' unless system('/bin/cp', '-cRp', header_source.to_s, headers.to_s)
    source = Pathname.new(directory).join('original.modulemap')
    source.binwrite(File.binread(proof_source.fetch('stagedModulemap').fetch('path')))
    proof = JSON.parse(JSON.generate(proof_source))
    proof['stagedModulemap']['path'] = source.to_s
    installer = Struct.new(:sandbox).new(sandbox)
    check.call(installer, proof, headers, source)
    results << { 'case' => name, 'status' => 'PASS' }
  end
end
missing_detected = false
begin
  refuses('intentionally no exception') {}
rescue ExpectedRefusalMissing
  missing_detected = true
end
raise 'Refusal test helper can accept a missing refusal' unless missing_detected
results << { 'case' => 'refusal helper rejects a nonthrowing control', 'status' => 'PASS' }
raise 'Original header fixture was mutated' if header_source.join('module.modulemap').exist?
result = { 'status' => 'ORIGINAL_RUBY_PROJECTION_CONTROLS_PASS', 'cases' => results,
           'count' => results.length, 'full_app_acceptance' => false }
output.join('RESULT.json').write(JSON.pretty_generate(result) + "\n")
puts JSON.generate(result)
