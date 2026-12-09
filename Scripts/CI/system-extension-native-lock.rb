# Consume the reviewed pure-JavaScript sanitizer successor without changing
# the original native producer manifests or their package/source predicates.
require 'digest'
require 'json'
require 'open3'
require 'pathname'
require 'stringio'
require 'zlib'

module MaktabahSystemNativeLock
  BEFORE = 'cb649ccd31a1a61a1ee30cb82dafaad3e42aa96f'.freeze
  AFTER = '1e7db4c9ce517c89fbae294c4ce299b9822f2bdc'.freeze
  OLD_LOCK = 'aa6f5988b249f37ff94e053ee877d41ee6dd2d68fb374c5abf2c53661ebcb5cd'.freeze
  NEW_LOCK = 'c9b941a7586191bc25a172b8033816928a3d010cec7e94ec3c0613e938b76cc4'.freeze
  UPSTREAM = 'Vendor/SefariaMobile/Upstream'.freeze
  PROOF = 'Scripts/CI/reviewed-sefaria-native-lock-equivalence.inputs.json'.freeze
  PROOF_SHA = 'd69740997fa27893192450dc48a9c916b2fd6e26876ab65eafb84096b54fd1ec'.freeze
  BASELINE = 'Scripts/CI/fixtures/sefaria-native-lock-cb649ccd.json.gz'.freeze
  BASELINE_ARCHIVE_SHA = 'a18293fc92249d46eef378a22d3bfe8eecb9b44090ce0308bd5d7cfa80d38bf7'.freeze
  CHANGED_ROWS = [
    '', 'node_modules/dayjs', 'node_modules/launder', 'node_modules/sanitize-html',
    'node_modules/sanitize-html/node_modules/dom-serializer',
    'node_modules/sanitize-html/node_modules/dom-serializer/node_modules/domhandler',
    'node_modules/sanitize-html/node_modules/dom-serializer/node_modules/entities',
    'node_modules/sanitize-html/node_modules/domelementtype',
    'node_modules/sanitize-html/node_modules/domhandler',
    'node_modules/sanitize-html/node_modules/domutils',
    'node_modules/sanitize-html/node_modules/domutils/node_modules/domhandler',
    'node_modules/sanitize-html/node_modules/entities',
    'node_modules/sanitize-html/node_modules/htmlparser2',
    'node_modules/sanitize-html/node_modules/is-plain-object',
    'node_modules/sanitize-html/node_modules/picocolors',
    'node_modules/sanitize-html/node_modules/postcss'
  ].freeze

  module_function

  def require!(condition, message)
    raise "Original native dependency lock: #{message}" unless condition
  end

  def sha(bytes)
    Digest::SHA256.hexdigest(bytes)
  end

  def regular_bytes(root, relative, limit: 2 * 1024 * 1024)
    path = root.join(relative)
    require!(path.file? && !path.symlink? && path.size <= limit &&
             path.realpath.to_s.start_with?(root.to_s + '/'),
             "Missing, oversized or foreign source input: #{relative}")
    path.binread
  end

  def git(root, *arguments)
    output, _error, status = Open3.capture3(
      { 'GIT_NO_LAZY_FETCH' => '1', 'GIT_TERMINAL_PROMPT' => '0', 'GIT_OPTIONAL_LOCKS' => '0' },
      'git', '-C', root.to_s, *arguments)
    require!(status.success?, "Cannot authenticate committed source: #{arguments.first}")
    output
  end

  def canonical(value)
    case value
    when Hash then value.keys.sort.to_h { |key| [key, canonical(value.fetch(key))] }
    when Array then value.map { |item| canonical(item) }
    else value
    end
  end

  def verify_rows!(before, current, proof)
    require!(before.reject { |key, _| key == 'packages' } ==
             current.reject { |key, _| key == 'packages' }, 'Lock metadata changed')
    old_packages = before.fetch('packages')
    new_packages = current.fetch('packages')
    require!(old_packages.length == 1737 && new_packages.length == 1737,
             'Original complete dependency inventory changed')
    changed = (old_packages.keys | new_packages.keys).select do |key|
      old_packages[key] != new_packages[key]
    end.sort
    require!(changed == CHANGED_ROWS.sort && proof.fetch('changed_lock_paths').sort == changed,
             'Dependency changes escaped the exact reviewed sanitizer closure')
    old_root = canonical(old_packages.fetch(''))
    new_root = canonical(new_packages.fetch(''))
    require!(old_root.fetch('dependencies').delete('sanitize-html') == '^1.20.1' &&
             new_root.fetch('dependencies').delete('sanitize-html') == '2.18.2' &&
             old_root == new_root, 'Original root dependency configuration changed')
    entries = proof.fetch('native_entries')
    require!(proof.fetch('native_entry_count') == 240 && entries.length == 240 &&
             entries.map { |row| row.fetch('path') }.uniq.length == 240,
             'Original native dependency proof membership changed')
    entries.each do |row|
      path = row.fetch('path')
      entry = new_packages.fetch(path)
      require!(entry == old_packages.fetch(path) && entry.fetch('version') == row.fetch('version') &&
               entry['integrity'] == row['integrity'] &&
               sha(JSON.generate(canonical(entry), ascii_only: true)) == row.fetch('entry_sha256'),
               "Original native/runtime/tool dependency changed: #{path}")
    end
    true
  end

  def verify_source!(root, source, raw, sanitizer_version)
    expected_gitlink = "160000 commit #{source}\t#{UPSTREAM}"
    require!(git(root, 'ls-tree', 'HEAD', '--', UPSTREAM).strip == expected_gitlink,
             'Current application does not select the reviewed original upstream')
    upstream = root.join(UPSTREAM)
    require!(upstream.directory? && !upstream.symlink? &&
             upstream.realpath.to_s.start_with?(root.to_s + '/') &&
             git(upstream, 'rev-parse', 'HEAD').strip == source,
             'Physical upstream is not the exact reviewed source')
    require!(git(upstream, 'show', source + ':package-lock.json').b == raw,
             'Physical lock differs from its original Git blob')
    package = regular_bytes(root, UPSTREAM + '/package.json')
    require!(git(upstream, 'show', source + ':package.json').b == package &&
             JSON.parse(package).fetch('dependencies').fetch('sanitize-html') == sanitizer_version,
             'Original package configuration changed')
    true
  end

  def verify!(root, historical_lock_sha)
    root = Pathname.new(root).realpath
    require!(historical_lock_sha == OLD_LOCK, 'Unreviewed original native manifest lock')
    raw = regular_bytes(root, UPSTREAM + '/package-lock.json')
    # An old lock is valid only for the unchanged original source. It cannot
    # downgrade a consumer whose committed gitlink selects the successor.
    return verify_source!(root, BEFORE, raw, '^1.20.1') if sha(raw) == historical_lock_sha
    require!(sha(raw) == NEW_LOCK, 'Host lock is not the exact reviewed sanitizer successor')
    proof_raw = regular_bytes(root, PROOF)
    require!(sha(proof_raw) == PROOF_SHA, 'Original native equivalence proof changed')
    proof = JSON.parse(proof_raw)
    require!(proof.fetch('status') == 'ORIGINAL_NATIVE_COHORT_ENTRY_CLOSURE_EQUAL' &&
             proof.fetch('base') == BEFORE && proof.fetch('source') == AFTER &&
             proof.fetch('old_lock_sha256') == OLD_LOCK && proof.fetch('new_lock_sha256') == NEW_LOCK &&
             proof.fetch('all_other_full_lock_entries_identical') == true &&
             proof.fetch('overrides_engines_scripts_equal') == true &&
             proof.fetch('package_changes') == [
               { 'path' => 'dependencies.sanitize-html', 'before' => '^1.20.1', 'after' => '2.18.2' }
             ], 'Native equivalence proof does not describe the fixed original source transition')
    verify_source!(root, AFTER, raw, '2.18.2')
    packed = regular_bytes(root, BASELINE)
    require!(sha(packed) == BASELINE_ARCHIVE_SHA, 'Original baseline lock snapshot changed')
    original = Zlib::GzipReader.wrap(StringIO.new(packed)) { |reader| reader.read(853_409) }
    require!(original.bytesize == 853_408 && sha(original) == OLD_LOCK,
             'Original baseline lock bytes changed')
    verify_rows!(JSON.parse(original), JSON.parse(raw), proof)
  end
end
