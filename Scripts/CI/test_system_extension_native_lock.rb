#!/usr/bin/env ruby
# Component controls over genuine locked inputs; no native/app acceptance.
require 'cocoapods'
require 'fileutils'
require 'rbconfig'
require 'time'
require_relative 'system-extension-auth-pods'

Adapter = MaktabahSystemNativeLock
original_root, fixture, original_hooks, output = ARGV.map { |value| Pathname.new(value).realpath }
upstream = fixture.join(Adapter::UPSTREAM)
lock_path = upstream.join('package-lock.json')
proof_path = fixture.join(Adapter::PROOF)
baseline_path = fixture.join(Adapter::BASELINE)
new_bytes = lock_path.binread
proof_bytes = proof_path.binread
proof = JSON.parse(proof_bytes)
old_bytes = Zlib::GzipReader.wrap(StringIO.new(baseline_path.binread), &:read)
before = JSON.parse(old_bytes)
current = JSON.parse(new_bytes)
results = []
started = Time.now.utc.iso8601(6)

def check(condition, message)
  raise message unless condition
end

class RefusalMissing < StandardError; end

def refuses(fragment)
  caught = nil
  begin
    yield
  rescue StandardError => error
    caught = error
  end
  raise RefusalMissing, 'Expected refusal did not occur' if caught.nil?
  raise "Unexpected refusal: #{caught.message}" unless caught.message.include?(fragment)
end

def copied(value)
  JSON.parse(JSON.generate(value))
end

def with_bytes(path, raw)
  saved = path.binread
  path.binwrite(raw)
  yield
ensure
  path.binwrite(saved) if saved
end

def with_symlink(path)
  original = path.sub_ext(path.extname + '.owned-original')
  check(!original.exist?, 'Symlink control destination exists')
  path.rename(original)
  path.make_symlink(original)
  yield
ensure
  path.unlink if path.symlink?
  original.rename(path) if original&.exist?
end

def gitlink(root, source)
  commands = [
    ['git', '-C', root.to_s, 'update-index', '--cacheinfo', '160000', source, Adapter::UPSTREAM],
    ['git', '-C', root.to_s, '-c', 'user.name=OTZ native lock component',
     '-c', 'user.email=component@example.invalid', 'commit', '--allow-empty', '-m', 'Component identity control']
  ]
  commands.each do |argv|
    _out, error, status = Open3.capture3(*argv)
    check(status.success?, "Private Git fixture failed: #{error}")
  end
end

cases = {
  'unchanged actual old native admission' => -> { MaktabahSystemNativeSources.admission(original_root) },
  'unchanged actual old auth admission' => -> { MaktabahSystemAuthPods.admission(original_root) },
  'original unadapted consumers refuse genuine successor' => lambda do
    runner = <<~'RUBY'
      require 'cocoapods'; require ARGV.fetch(0)
      rows = {}
      { native: MaktabahSystemNativeSources, auth: MaktabahSystemAuthPods }.each do |name, owner|
        begin
          owner.admission(ARGV.fetch(1)); rows[name] = { accepted: true }
        rescue StandardError => error
          rows[name] = { accepted: false, error: error.message }
        end
      end
      puts JSON.generate(rows)
    RUBY
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, '-e', runner,
      original_hooks.join('system-extension-auth-pods.rb').to_s, fixture.to_s)
    output.join('unadapted-successor.stdout').write(stdout)
    output.join('unadapted-successor.stderr').write(stderr)
    check(status.success?, "Original consumer control failed before admission: #{stderr}")
    observed = JSON.parse(stdout)
    check(observed.fetch('native').fetch('accepted') == false &&
      observed.fetch('native').fetch('error').end_with?('Original JavaScript dependency lock changed'),
      "Original native mismatch was not reproduced: #{observed}")
    check(observed.fetch('auth').fetch('accepted') == false &&
      observed.fetch('auth').fetch('error').end_with?('Original dependency lock changed'),
      "Original auth mismatch was not reproduced: #{observed}")
  end,
  'exact original successor native admission' => -> { MaktabahSystemNativeSources.admission(fixture) },
  'exact original successor auth admission' => -> { MaktabahSystemAuthPods.admission(fixture) },
  'complete1737 rows and240 native entries validate' => -> { Adapter.verify_rows!(before, current, proof) },
  'arbitrary alternate native manifest lock refuses' => lambda do
    refuses('Unreviewed original native manifest lock') { Adapter.verify!(fixture, Adapter::NEW_LOCK) }
  end,
  'unreviewed lock whitespace refuses' => lambda do
    with_bytes(lock_path, new_bytes + "\n") do
      refuses('not the exact reviewed') { Adapter.verify!(fixture, Adapter::OLD_LOCK) }
    end
  end,
  'rehashed arbitrary sanitizer closure refuses' => lambda do
    changed = copied(current)
    changed.fetch('packages').fetch('node_modules/sanitize-html')['version'] = '2.18.3'
    raw = JSON.pretty_generate(changed)
    fake_proof = copied(proof)
    fake_proof['new_lock_sha256'] = Adapter.sha(raw)
    with_bytes(lock_path, raw) do
      with_bytes(proof_path, JSON.generate(fake_proof)) do
        refuses('not the exact reviewed') { Adapter.verify!(fixture, Adapter::OLD_LOCK) }
      end
    end
  end,
  'changed equivalence receipt refuses' => lambda do
    with_bytes(proof_path, proof_bytes + "\n") do
      refuses('equivalence proof changed') { Adapter.verify!(fixture, Adapter::OLD_LOCK) }
    end
  end,
  'changed baseline archive refuses' => lambda do
    with_bytes(baseline_path, baseline_path.binread + 'changed') do
      refuses('baseline lock snapshot changed') { Adapter.verify!(fixture, Adapter::OLD_LOCK) }
    end
  end,
  'proof symlink refuses' => lambda do
    with_symlink(proof_path) do
      refuses('foreign source input') { Adapter.verify!(fixture, Adapter::OLD_LOCK) }
    end
  end,
  'baseline symlink refuses' => lambda do
    with_symlink(baseline_path) do
      refuses('foreign source input') { Adapter.verify!(fixture, Adapter::OLD_LOCK) }
    end
  end,
  'lock symlink refuses' => lambda do
    with_symlink(lock_path) do
      refuses('foreign source input') { Adapter.verify!(fixture, Adapter::OLD_LOCK) }
    end
  end,
  'old lock cannot downgrade current main gitlink' => lambda do
    with_bytes(lock_path, old_bytes) do
      refuses('does not select') { Adapter.verify!(fixture, Adapter::OLD_LOCK) }
    end
  end,
  'wrong main gitlink refuses' => lambda do
    begin
      gitlink(fixture, Adapter::BEFORE)
      refuses('does not select') { Adapter.verify!(fixture, Adapter::OLD_LOCK) }
    ensure
      gitlink(fixture, Adapter::AFTER)
    end
  end,
  'dirty actual package json refuses' => lambda do
    path = upstream.join('package.json')
    with_bytes(path, path.binread + "\n") do
      refuses('package configuration changed') { Adapter.verify!(fixture, Adapter::OLD_LOCK) }
    end
  end,
  'unrelated dependency row refuses' => lambda do
    changed = copied(current)
    changed.fetch('packages').fetch('node_modules/@expo/cli')['license'] = 'component-control'
    refuses('escaped the exact reviewed') { Adapter.verify_rows!(before, changed, proof) }
  end,
  'unreviewed root dependency field refuses' => lambda do
    changed = copied(current)
    changed.fetch('packages').fetch('').fetch('dependencies')['react'] = '0.0.0-component-control'
    refuses('root dependency configuration changed') { Adapter.verify_rows!(before, changed, proof) }
  end,
  'whole lock metadata refuses' => lambda do
    changed = copied(current)
    changed['lockfileVersion'] = 4
    refuses('Lock metadata changed') { Adapter.verify_rows!(before, changed, proof) }
  end,
  'missing unrelated row refuses' => lambda do
    changed = copied(current)
    changed.fetch('packages').delete('node_modules/@expo/cli')
    refuses('complete dependency inventory changed') { Adapter.verify_rows!(before, changed, proof) }
  end,
  'missing native proof member refuses' => lambda do
    changed = copied(proof)
    changed.fetch('native_entries').pop
    refuses('proof membership changed') { Adapter.verify_rows!(before, current, changed) }
  end,
  'duplicated native proof member refuses' => lambda do
    changed = copied(proof)
    changed.fetch('native_entries')[-1] = changed.fetch('native_entries').first
    refuses('proof membership changed') { Adapter.verify_rows!(before, current, changed) }
  end,
  'altered full native entry checksum refuses' => lambda do
    changed = copied(proof)
    changed.fetch('native_entries').first['entry_sha256'] = '0' * 64
    refuses('native/runtime/tool dependency changed') { Adapter.verify_rows!(before, current, changed) }
  end,
  'same fabricated native row on both sides refuses' => lambda do
    old = copied(before)
    new = copied(current)
    old.fetch('packages').fetch('node_modules/@expo/cli')['version'] = '0.0.0'
    new.fetch('packages').fetch('node_modules/@expo/cli')['version'] = '0.0.0'
    refuses('native/runtime/tool dependency changed') { Adapter.verify_rows!(old, new, proof) }
  end,
  'changed whitelist refuses' => lambda do
    changed = copied(proof)
    changed.fetch('changed_lock_paths') << 'node_modules/@expo/cli'
    refuses('escaped the exact reviewed') { Adapter.verify_rows!(before, current, changed) }
  end,
  'refusal harness rejects a nonthrowing block' => lambda do
    caught = false
    begin
      refuses('intentionally absent') {}
    rescue RefusalMissing
      caught = true
    end
    check(caught, 'The refusal harness accepted a missing refusal')
  end,
  'final exact native and auth admissions remain repeatable' => lambda do
    MaktabahSystemNativeSources.admission(fixture)
    MaktabahSystemAuthPods.admission(fixture)
    check(lock_path.binread == new_bytes && proof_path.binread == proof_bytes,
          'A control did not restore its owned input')
  end
}

cases.each do |name, body|
  begin
    body.call
    results << { 'case' => name, 'status' => 'PASS' }
  rescue StandardError => error
    results << { 'case' => name, 'status' => 'FAIL', 'error' => error.message,
                 'type' => error.class.name, 'trace' => error.backtrace.first(5) }
  end
end
failed = results.count { |row| row.fetch('status') == 'FAIL' }
result = { 'status' => failed.zero? ? 'ORIGINAL_NATIVE_LOCK_CONTROLS_PASS' : 'ORIGINAL_NATIVE_LOCK_CONTROLS_FAILED',
           'started' => started, 'finished' => Time.now.utc.iso8601(6), 'count' => results.length,
           'passed' => results.length - failed, 'failed' => failed, 'cases' => results,
           'full_app_acceptance' => false, 'native_compilation_performed' => false }
output.join('RESULT.json').write(JSON.pretty_generate(result) + "\n")
puts JSON.generate(result)
exit(failed.zero? ? 0 : 1)
