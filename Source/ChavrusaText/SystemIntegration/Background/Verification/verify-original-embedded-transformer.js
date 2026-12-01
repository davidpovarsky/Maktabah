'use strict';

// Real installed Expo/SVG Babel transformation. This is syntax/source evidence,
// not a Metro bundle, native React host or device-runtime acceptance.
const fs = require('fs');
const path = require('path');
const assert = require('node:assert/strict');
const repo = path.resolve(__dirname, '../../../../..');
const integration = path.join(repo, 'Vendor/SefariaMobile/Integration');
const patch = require(path.join(integration, 'Transformers/original-storage-patch'));
const transformer = require(path.join(integration, 'Transformers/embedded-transformer'));
const original = process.argv[2] ? path.resolve(process.argv[2]) : patch.upstreamDirectory;

async function verify() {
  const files = [
    ...patch.manifest.files.map(row => ({ name: row.path,
      read: path.join(original, row.path), filename: path.join(patch.upstreamDirectory, row.path),
      marker: 'ChavrusaStoragePaths' })),
    { name: 'chavrusaRPCFacade.js', read: path.join(integration, 'JS/chavrusaRPCFacade.js'),
      filename: path.join(integration, 'JS/chavrusaRPCFacade.js'), marker: 'runtime.originalLibraryStorage' },
    { name: 'ChavrusaStoragePaths.js', read: path.join(integration, 'JS/ChavrusaStoragePaths.js'),
      filename: path.join(integration, 'JS/ChavrusaStoragePaths.js'), marker: 'isExtensionHost' },
  ];
  for (const file of files) {
    const result = await transformer.transform({
      src: fs.readFileSync(file.read, 'utf8'), filename: file.filename,
      options: { platform: 'ios', dev: false, minify: false, hot: false,
        projectRoot: patch.upstreamDirectory, enableBabelRCLookup: true,
        enableBabelRuntime: true, hermesParser: false, customTransformOptions: {},
        experimentalImportSupport: false, inlineRequires: false },
    });
    assert(result?.ast && JSON.stringify(result.ast).includes(file.marker));
    console.log('PASS original Expo/SVG Babel transformer: ' + file.name);
  }
  console.log(JSON.stringify({ transformed_files: files.length,
    native_runtime_executed: false, bundle_built: false, patch_cache_key: patch.cacheKey() }));
}
verify().catch(error => { console.error(error); process.exitCode = 1; });
