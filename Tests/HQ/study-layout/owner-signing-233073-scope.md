# Owner review scope for 233073 — unsigned snapshot

Candidate: `233073f80b5bc4434cc03a99de7999fd279d305d`. Task base: `df87ef96b941864829ce3d00084e7d0c974ff7fb`.

**56 paths require signatures: 10 changed for this task; 46 are unchanged inherited release-base content.** The original script publicly verified 23 reusable attestations. No unexpected task-modified protected path was found. This ledger concerns source authorization, not native or functional acceptance.

## Ten task changes

| Patch ID | Protected path | Implemented scope |
| --- | --- | --- |
| OWNER_PATCH_003 | Maktabah.xcodeproj/project.pbxproj | Register the downstream study data, layout, renderer and action files in the existing app targets, including required shared model memberships. |
| OWNER_PATCH_074 | Source/Features/Reader/Models/ReaderState.swift | Persist optional study-layout preferences with decodeIfPresent compatibility and equality tracking for original reader snapshots. |
| OWNER_PATCH_075 | Source/Features/Reader/ViewModel/Extensions/Reader+Annotation.swift | Load verified projections of canonical segment annotations into the original reader and route edits back to original stored local ranges. |
| OWNER_PATCH_021 | Source/Features/Reader/ViewModel/ReaderViewModel.swift | Expose a weak native TextKit viewport callback for the actual visible source character index. |
| OWNER_PATCH_026 | Source/Features/Reader/iOS/Toolbar/iOSReaderBottomToolbarView.swift | Add the study-layout menu to the existing reader toolbar. |
| OWNER_PATCH_076 | Source/Features/Reader/iOS/ViewOptionsView.swift | Add supported study-layout options inside the existing themed reader settings. |
| OWNER_PATCH_030 | Source/Features/Reader/iOS/iOSReaderView.swift | Host optional study layouts around the existing original reader content and keep reading-mode gestures appropriate to the active layout. |
| OWNER_PATCH_043 | Source/UI/iOS/Managers/iOSNavigationManager.swift | Carry and normalize optional per-tab study preferences during original tab persistence and backend switching. |
| OWNER_PATCH_044 | Source/UI/iOS/Managers/iOSReaderSessionManager.swift | Carry optional study preferences through the existing legacy reader-session migration. |
| OWNER_PATCH_050 | Source/UI/iOS/Wrappers/iOSIbarotTextView.swift | Map the original live TextKit viewport to a verified source index using current book/content/render identity and weak captures; no text-occurrence matching. |

## Forty-six inherited paths

Every listed file has identical Git mode, object type and blob at df87 and the candidate. The canonical preview classification is retained; new-to-register is not new-to-this-task.

| Patch ID | Protected path | Canonical reason |
| --- | --- | --- |
| OWNER_PATCH_004 | Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_005 | Source/Core/CloudKit/CloudKitCoreManager.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_056 | Source/Core/Configuration/NetworkMonitor.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_057 | Source/Core/Database/CloudKitSyncManager.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_006 | Source/Core/Database/SQLiteDatabase.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_007 | Source/Features/Annotations/Database/AnnotationRepository.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_058 | Source/Features/Annotations/Database/AnnotationStore.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_059 | Source/Features/Annotations/ViewModel/AnnotationViewModel.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_008 | Source/Features/Annotations/iOS/AnnotationListView.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_060 | Source/Features/Annotations/iOS/AnnotationViewControllerWrapper.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_061 | Source/Features/Annotations/iOS/iOSAnVC+TagFilter.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_062 | Source/Features/Annotations/iOS/iOSAnnotationViewController.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_063 | Source/Features/Bookmarks/ViewModel/Extensions/Results+Load.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_064 | Source/Features/Bookmarks/ViewModel/ResultsViewModel.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_065 | Source/Features/Bookmarks/iOS/iOSSavedResultsView.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_066 | Source/Features/History/ViewModel/Extensions/History+Database.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_067 | Source/Features/History/ViewModel/HistoryViewModel.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_068 | Source/Features/History/iOS/HistoryComponents.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_069 | Source/Features/History/iOS/iOSHistoryView.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_070 | Source/Features/Library/Models/CategoryData.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_071 | Source/Features/Library/ViewModel/LibraryViewModel.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_072 | Source/Features/Library/iOS/LibraryViewControllerWrapper.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_015 | Source/Features/Library/iOS/iOSLibraryView.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_073 | Source/Features/Library/iOS/iOSLibraryViewController.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_017 | Source/Features/Reader/ViewModel/BookTOCViewModel.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_018 | Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_023 | Source/Features/Reader/iOS/Toolbar/TOCNodeRow.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_028 | Source/Features/Reader/iOS/Toolbar/iOSTOCView.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_029 | Source/Features/Reader/iOS/iOSAnnotationEditorSheet.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_077 | Source/Features/Reader/iOS/iOSBookInfoAnchoredCard.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_078 | Source/Features/Reader/iOS/iOSBookInfoView.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_055 | Source/Features/Reader/iOS/iOSReaderTabView.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_031 | Source/Features/Reader/iOS/iOSReaderWorkspaceView.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_033 | Source/Features/Search/ViewModel/Extensions/Search+Execution.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_034 | Source/Features/Search/ViewModel/SearchViewModel.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_036 | Source/Features/Search/iOS/SearchModeView.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_037 | Source/Features/Search/iOS/SearchResultsListView.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_038 | Source/Features/Search/iOS/iOSSearchFilterViewController.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_039 | Source/Features/Setting/SettingsView.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_040 | Source/Localizable.xcstrings | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_041 | Source/UI/iOS/MaktabahApp.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_079 | Source/UI/iOS/Views/Common/BaseHierarchicalListViewController.swift | NEW_PROTECTED_PATH |
| OWNER_PATCH_046 | Source/UI/iOS/Views/Common/iOSHierarchicalCollectionViewController.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_047 | Source/UI/iOS/Views/iOSMainView.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_048 | Source/UI/iOS/Views/iPadLayout.swift | CHANGED_EXISTING_APPROVED_PATH |
| OWNER_PATCH_049 | Source/UI/iOS/Views/iPhoneLayout.swift | CHANGED_EXISTING_APPROVED_PATH |

Manifest SHA256: `3494e2899a1bba01a841ce0efb7b453e9853e4cbe9fe43ec9df901f22427d4e0`.

Strict reviewed-delta SHA256: `4d11fd1eb8cff9d026a322a4fe84fa02208a1e5e52b2d88c84740d96e670cf09`.

The exact source-only task patch is preserved alongside this ledger. No canonical input, registry, attestation, key or verifier was modified.
