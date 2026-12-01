'use strict';

// Source path configuration, consumed by the exact reviewed two-file build
// patch. This never replaces or aliases expo-file-system or original readers.
const { NativeModules } = require('react-native');
const FileSystem = require('expo-file-system/legacy');
const nativeBridge = NativeModules.ChavrusaSefariaBridgeModule;
const constants = typeof nativeBridge?.getConstants === 'function'
  ? nativeBridge.getConstants() : nativeBridge;
const storage = constants?.originalLibraryStorage;

function directoryURI(value) {
  // Only native FileManager file-directory URIs can enter this boundary.
  return typeof value === 'string' && /^file:\/\/\/[^?#\r\n]+\/$/.test(value);
}

const sharedReady = storage?.schema === 1 && storage.sharedReady === true;
if (storage?.isExtension && !sharedReady) {
  throw new Error('ORIGINAL_LIBRARY_OWNER_PREPARATION_REQUIRED');
}
if (sharedReady && !directoryURI(storage.libraryDirectory)) {
  throw new Error('ORIGINAL_LIBRARY_DIRECTORY_INVALID');
}
if (storage?.isExtension && !directoryURI(storage.expansionDirectory)) {
  throw new Error('ORIGINAL_LIBRARY_EXPANSION_DIRECTORY_INVALID');
}

// Main-app fallback is byte-compatible with the original path initializers.
// It is admitted only when native migration kept the original source in place.
const libraryDirectory = sharedReady
  ? storage.libraryDirectory.replace(/\/$/, '') : `${FileSystem.documentDirectory}library`;
const expansionDirectory = storage?.isExtension
  ? storage.expansionDirectory : FileSystem.documentDirectory;

const isExtensionHost = storage?.isExtension === true;
module.exports = Object.freeze({ libraryDirectory, expansionDirectory, isExtensionHost });
