zstd_library_dir="$(brew --prefix zstd)/lib"
test -f "$zstd_library_dir/libzstd.dylib"
xcrun swiftc \
  -L "$zstd_library_dir" -lzstd -Xlinker -rpath -Xlinker "$zstd_library_dir" \
  -DTESTING \
  -D OTZARIA_INSPECTOR_MAPPING_TESTS \
  Source/LibraryBackend/LibraryBackendModels.swift \
  Source/LibraryBackend/LibraryBackendProtocols.swift \
  Source/LibraryBackend/StudyLayout/LibraryStudyLayoutPreferences.swift \
  Source/LibraryBackend/StudyLayout/LibraryStudyModels.swift \
  Source/LibraryBackend/LibraryPresentationPolicy+Display.swift \
  Source/LibraryBackend/BackendCoordinator.swift \
  Source/LibraryBackend/LegacyIdentityRegistry.swift \
  Source/ChavrusaText/SystemIntegration/Writes/Storage/LegacyIdentitySharedDatabase.swift \
  Source/ChavrusaText/SystemIntegration/Writes/Storage/MaktabahUserDataFileLease.swift \
  Source/Core/Database/SQLiteDatabase.swift \
  Source/Core/Database/ZstdDecompressor.swift \
  Source/Core/Database/ZSTDContextWrapper.swift \
  Source/Core/Database/ZstdShim.swift \
  Source/Core/Configuration/AppLogger.swift \
  Source/LibraryBackend/MaktabahSearchSnippetFormatter.swift \
  Source/Sefaria/Domain/SefariaModels.swift \
  Source/Sefaria/Domain/SefariaNavigationParser.swift \
  Source/Sefaria/Network/SefariaDTOs.swift \
  Source/Sefaria/Network/SefariaNetworkConfiguration.swift \
  Source/Sefaria/Network/SefariaHTTPClient.swift \
  Source/Sefaria/Cache/SefariaDiskCache.swift \
  Source/Sefaria/Network/SefariaRemoteStore.swift \
  Source/Sefaria/Reading/SefariaHybridNavigationStore.swift \
  Source/Sefaria/Offline/SefariaExportModels.swift \
  Source/Sefaria/Downloads/SefariaPackagePolicy.swift \
  Source/Otzaria/Core/String+OtzariaText.swift \
  Source/Otzaria/Domain/OtzariaModels.swift \
  Source/Otzaria/Reading/OtzariaLineAnchor.swift \
  Source/Otzaria/Reading/OtzariaReadingUnit.swift \
  Source/Otzaria/Reading/OtzariaReadingUnitDescriptor.swift \
  Source/Otzaria/Reading/OtzariaRelationshipClassifier.swift \
  Source/Otzaria/Reading/OtzariaLineSourcesService.swift \
  Source/Otzaria/Reading/OtzariaInspectorRelationshipsProvider.swift \
  Source/Otzaria/Compatibility/OtzariaGenericBackendAdapter.swift \
  Source/Core/SearchEngine/SearchMode.swift \
  Source/Otzaria/Search/OtzariaSearchMode.swift \
  Source/Otzaria/Search/OtzariaSearchModels.swift \
  Source/ZayitSearch/UnifiedSearchScope.swift \
  Source/ChavrusaText/Localization/ChavrusaTextLocalizationResolver.swift \
  Source/ChavrusaText/Localization/TalmudHebrewAddressFormatter.swift \
  Vendor/SefariaNativeTests/TestSupport.swift \
  Vendor/SefariaNativeTests/LocatorAndRefTests.swift \
  Vendor/SefariaNativeTests/DecodingTests.swift \
  Vendor/SefariaNativeTests/NavigationAndPackageTests.swift \
  Vendor/SefariaNativeTests/LegacyIdentityRegistryTests.swift \
  Vendor/SefariaNativeTests/BackendCoordinatorTests.swift \
  Vendor/SefariaNativeTests/UnifiedSearchArchitectureTests.swift \
  Vendor/SefariaNativeTests/SefariaNativeTestMain.swift \
  -o "$RUNNER_TEMP/sefaria-native-tests"
"$RUNNER_TEMP/sefaria-native-tests"
