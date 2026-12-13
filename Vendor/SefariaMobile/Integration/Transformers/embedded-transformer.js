'use strict';

const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

// The original SVG/Expo transformer still owns all transformation. Only the
// explicit reviewed path diff is applied first; the upstream checkout is clean.
const patch = require('./original-storage-patch');
const original = require(require.resolve('react-native-svg-transformer',
  { paths: [patch.upstreamDirectory] }));

const gestureEntryPoints = new Set([
  path.resolve(__dirname, '../JS/ChavrusaRoot.js'),
  path.join(patch.upstreamDirectory, 'index.js'),
]);

function applyGestureRootCompatibility(source, filename) {
  if (!gestureEntryPoints.has(path.resolve(filename))) {
    return source;
  }

  const oldImport = "import { gestureHandlerRootHOC } from 'react-native-gesture-handler';";
  const newImport = "import { GestureHandlerRootView } from 'react-native-gesture-handler';";
  const oldWrapper = 'const ReaderAppGesturified = gestureHandlerRootHOC(ReaderApp);';
  const newWrapper = [
    'function ReaderAppGesturified(props) {',
    '  return React.createElement(GestureHandlerRootView, { style: { flex: 1 } },',
    '    React.createElement(ReaderApp, props));',
    '}',
  ].join('\n');

  if (source.split(oldImport).length !== 2 || source.split(oldWrapper).length !== 2) {
    throw new Error('Original Sefaria gesture root entry changed: ' + filename);
  }

  return source.replace(oldImport, newImport).replace(oldWrapper, newWrapper);
}

module.exports = {
  transform(args) {
    const src = args.options?.platform === 'ios'
      ? applyGestureRootCompatibility(patch.applyOriginalStoragePatch(args.src, args.filename), args.filename)
      : args.src;
    return original.transform({ ...args, src });
  },
  getCacheKey(...args) {
    return crypto.createHash('sha256')
      .update(fs.readFileSync(__filename))
      .update(patch.cacheKey())
      .update(typeof original.getCacheKey === 'function' ? original.getCacheKey(...args) : '')
      .digest('hex');
  },
};
