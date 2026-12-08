'use strict';

const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const integrationDirectory = path.resolve(__dirname, '..');
const upstreamDirectory = path.resolve(integrationDirectory, '../Upstream');
const manifestPath = path.join(integrationDirectory, 'Patches/original-storage-paths-v1.json');
const patchPath = path.join(integrationDirectory, 'Patches/original-storage-paths-v1.patch');
const manifestBytes = fs.readFileSync(manifestPath);
const manifest = JSON.parse(manifestBytes);
const digest = input => crypto.createHash('sha256').update(input).digest('hex');

if (manifest.schema !== 'maktabah.sefaria-original-storage-paths/1'
    || manifest.upstream_gitlink !== 'cb649ccd31a1a61a1ee30cb82dafaad3e42aa96f'
    || manifest.scope !== 'ORIGINAL_LIBRARY_PATH_CONFIGURATION_ONLY'
    || JSON.stringify(manifest.files.map(row => row.path)) !== '["DownloadControl.js","offline.js"]'
    || digest(fs.readFileSync(patchPath)) !== manifest.patch_sha256) {
  throw new Error('Unreviewed original Sefaria storage path patch');
}
const rows = new Map(manifest.files.map(row => [row.path, row]));

function applyOriginalStoragePatch(source, filename) {
  const relative = path.relative(upstreamDirectory, path.resolve(filename)).split(path.sep).join('/');
  const row = rows.get(relative);
  if (!row) { return source; }
  if (digest(source) !== row.input_sha256) {
    throw new Error('Original Sefaria source drift: ' + relative);
  }
  let output = source;
  for (const replacement of row.replacements) {
    if (!replacement.before || output.split(replacement.before).length !== 2) {
      throw new Error('Non-unique reviewed Sefaria path hook: ' + relative);
    }
    output = output.replace(replacement.before, replacement.after);
  }
  if (digest(output) !== row.output_sha256) {
    throw new Error('Reviewed Sefaria patch output drift: ' + relative);
  }
  return output;
}

function cacheKey() {
  return digest(Buffer.concat([
    manifestBytes, fs.readFileSync(patchPath), fs.readFileSync(__filename),
    fs.readFileSync(path.join(integrationDirectory, 'JS/ChavrusaStoragePaths.js')),
  ]));
}

module.exports = { applyOriginalStoragePatch, cacheKey, manifest, upstreamDirectory };
