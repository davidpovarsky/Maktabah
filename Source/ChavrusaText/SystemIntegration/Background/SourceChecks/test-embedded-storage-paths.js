'use strict';

// Source/path contract checks. Native React/Expo execution remains a separate
// gate: the VM replaces only the native constants and legacy filesystem values.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const repo = path.resolve(__dirname, '../../../../..');
const integration = path.join(repo, 'Vendor/SefariaMobile/Integration');
const patch = require(path.join(integration, 'Transformers/original-storage-patch'));
const sourceRoot = process.argv[2] ? path.resolve(process.argv[2]) : patch.upstreamDirectory;
const moduleSource = fs.readFileSync(path.join(integration, 'JS/ChavrusaStoragePaths.js'), 'utf8');
let passed = 0;
function check(name, operation) {
  operation();
  passed += 1;
  console.log('PASS ' + name);
}
function paths(storage, getter = false) {
  const fileSystem = Object.freeze({ documentDirectory: 'file:///private/Documents/',
    cacheDirectory: 'file:///private/Caches/', bundleDirectory: 'file:///bundle/' });
  const bridge = getter ? { getConstants: () => ({ originalLibraryStorage: storage }) }
    : { originalLibraryStorage: storage };
  const context = { module: { exports: {} }, require(name) {
    if (name === 'react-native') { return { NativeModules: { ChavrusaSefariaBridgeModule: bridge } }; }
    if (name === 'expo-file-system/legacy') { return fileSystem; }
    throw new Error('Unexpected module dependency: ' + name);
  } };
  vm.runInNewContext(moduleSource, context, { filename: 'ChavrusaStoragePaths.js' });
  assert.deepEqual(Object.keys(fileSystem), ['documentDirectory', 'cacheDirectory', 'bundleDirectory']);
  return context.module.exports;
}
check('Original main-app defaults remain unchanged before migration', () => {
  const value = paths({ schema: 1, sharedReady: false, isExtension: false });
  assert.equal(value.libraryDirectory, 'file:///private/Documents/library');
  assert.equal(value.expansionDirectory, 'file:///private/Documents/');
});
check('Shared main-app corpus keeps original private expansion and filesystem', () => {
  const value = paths({ schema: 1, sharedReady: true, isExtension: false,
    libraryDirectory: 'file:///shared/SefariaMobile/Library/' }, true);
  assert.equal(value.libraryDirectory, 'file:///shared/SefariaMobile/Library');
  assert.equal(value.expansionDirectory, 'file:///private/Documents/');
});
check('Cold extension cannot invent a missing original library', () => {
  assert.throws(() => paths({ schema: 1, sharedReady: false, isExtension: true }),
    /ORIGINAL_LIBRARY_OWNER_PREPARATION_REQUIRED/);
});
check('Extension shares corpus and keeps expansion private', () => {
  const value = paths({ schema: 1, sharedReady: true, isExtension: true,
    libraryDirectory: 'file:///shared/SefariaMobile/Library/',
    expansionDirectory: 'file:///private/Caches/Expansion/runtime/' });
  assert.equal(value.libraryDirectory, 'file:///shared/SefariaMobile/Library');
  assert.equal(value.expansionDirectory, 'file:///private/Caches/Expansion/runtime/');
});
check('Malformed native paths fail closed', () => {
  assert.throws(() => paths({ schema: 1, sharedReady: true, isExtension: true,
    libraryDirectory: 'https://example.invalid/', expansionDirectory: 'file:///private/cache/' }),
    /ORIGINAL_LIBRARY_DIRECTORY_INVALID/);
  assert.throws(() => paths({ schema: 1, sharedReady: true, isExtension: true,
    libraryDirectory: 'file:///shared/library/' }), /ORIGINAL_LIBRARY_EXPANSION_DIRECTORY_INVALID/);
});
for (const row of patch.manifest.files) {
  check('Exact pinned original diff: ' + row.path, () => {
    const input = fs.readFileSync(path.join(sourceRoot, row.path), 'utf8');
    const filename = path.join(patch.upstreamDirectory, row.path);
    const output = patch.applyOriginalStoragePatch(input, filename);
    assert.notEqual(output, input);
    assert.throws(() => patch.applyOriginalStoragePatch(input + '\n// upstream drift\n', filename),
      /Original Sefaria source drift/);
  });
}
check('Unrelated original modules are byte-preserved', () => {
  const original = "const history = FileSystem.documentDirectory + 'history';\n";
  assert.equal(patch.applyOriginalStoragePatch(original,
    path.join(patch.upstreamDirectory, 'history.js')), original);
});
console.log(JSON.stringify({ checks: passed, source_root: sourceRoot,
  upstream_gitlink: patch.manifest.upstream_gitlink, patch_cache_key: patch.cacheKey(),
  native_runtime_executed: false, bundle_built: false }));
