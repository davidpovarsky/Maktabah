'use strict';

// The original SVG/Expo transformer still owns all transformation. Only the
// explicit reviewed path diff is applied first; the upstream checkout is clean.
const patch = require('./original-storage-patch');
const original = require(require.resolve('react-native-svg-transformer',
  { paths: [patch.upstreamDirectory] }));

module.exports = {
  transform(args) {
    const src = args.options?.platform === 'ios'
      ? patch.applyOriginalStoragePatch(args.src, args.filename) : args.src;
    return original.transform({ ...args, src });
  },
  getCacheKey(...args) {
    return patch.cacheKey() + ':' + (typeof original.getCacheKey === 'function'
      ? original.getCacheKey(...args) : '');
  },
};
