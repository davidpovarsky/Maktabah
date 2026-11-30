const path = require('path');
const fs = require('fs');
const upstreamDir = path.resolve(__dirname, '../Upstream');
const integrationDir = __dirname;
const repoRoot = path.resolve(__dirname, '../../..');
// An admitted read-only dependency installation can live outside this checkout.
const dependenciesDir = fs.realpathSync(path.resolve(upstreamDir, 'node_modules'));

const { getDefaultConfig } = require(require.resolve('expo/metro-config', { paths: [upstreamDir] }));
const { mergeConfig } = require(require.resolve('@react-native/metro-config', { paths: [upstreamDir] }));

const defaultConfig = getDefaultConfig(upstreamDir);
const { assetExts, sourceExts } = defaultConfig.resolver;

const firebaseMocks = {
  '@react-native-firebase/app': path.resolve(integrationDir, 'JS/mocks/firebase-app.js'),
  '@react-native-firebase/crashlytics': path.resolve(integrationDir, 'JS/mocks/firebase-crashlytics.js'),
  '@react-native-firebase/analytics': path.resolve(integrationDir, 'JS/mocks/firebase-analytics.js'),
  '@react-native-firebase/remote-config': path.resolve(integrationDir, 'JS/mocks/firebase-remote-config.js'),
};

const defaultResolveRequest = defaultConfig.resolver && defaultConfig.resolver.resolveRequest;

const embeddedConfig = {
  watchFolders: [
    upstreamDir,
    integrationDir,
    repoRoot,
    dependenciesDir,
  ],
  transformer: {
    babelTransformerPath: path.resolve(integrationDir, 'Transformers/embedded-transformer.js'),
  },
  resolver: {
    assetExts: assetExts.filter((ext) => ext !== 'svg'),
    sourceExts: [...sourceExts, 'svg'],
    extraNodeModules: firebaseMocks,
    nodeModulesPaths: [
      path.resolve(upstreamDir, 'node_modules'),
    ],
    resolveRequest: (context, moduleName, platform) => {
      for (const [pkg, mockPath] of Object.entries(firebaseMocks)) {
        if (moduleName === pkg || moduleName.startsWith(pkg + '/')) {
          return {
            filePath: mockPath,
            type: 'sourceFile',
          };
        }
      }
      if (typeof defaultResolveRequest === 'function') {
        return defaultResolveRequest(context, moduleName, platform);
      }
      return context.resolveRequest(context, moduleName, platform);
    },
  },
};

module.exports = mergeConfig(defaultConfig, embeddedConfig);
