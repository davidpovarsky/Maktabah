# Explicit original Task ownership baseline

The first complete raw7fb component baseline was compiled with actual Xcode27.2 / Apple Swift6.4.2, Swift6, complete strict concurrency and warnings-as-errors. It failed at the original nested weak self capture in OtzariaLibraryUpdateView.swift. No runtime case executed: 50 pair cases NOT_RUN. The exact original diagnostic, command/result, checked resource/process admission and original packet d90a51dfd60e9494ea6a0a4f10fa2722cdca120e are retained.

The compiler says that the outer install Task implicitly captures self strongly. The controller's original defer, context validation, cancellation state and committed-result publication all use this strong self across await; the original owner remains alive until its install task drains. The one-line explicit `Task { [self] in` records exactly that same existing ownership. It neither weakens the Task lifetime nor replaces it with a weak owner.

A separate source commit f181145e1076df676da8a9b03d7267f41a14fcf9 on otz/library-capture-baseline-e4c21e0a contains ONLY this one-line original Settings declaration, parent7fb. CAPTURE-BASELINE.json contains its exact diff and source hashes. The next behavioral pair uses that qualified compiler baseline and the identical capture declaration in the candidate. It is not a claim that raw7fb compiled. All25 fixed cases, their13 expected baseline failures, strict flags and original adapter/model/policy/exclusive-update bodies remain unchanged.

Original outer Task closure (before repair):

```swift
        installTask = Task {
            var acquiredResourceOwner = false
            defer {
                isInstalling = false
                canCancel = false
                installTask = nil
                // Also resume interrupted readers after a cancelled/failed
                // download against the still-installed previous snapshot.
                if acquiredResourceOwner, BackendCoordinator.shared.activeBackendID == .otzaria {
                    LibraryDataManager.shared.resetState()
                    NotificationCenter.default.post(name: .otzariaManagedLibraryDidUpdate, object: nil)
                }
            }
            do {
                try validateContext(selection: selection, manifest: manifest)
                let result = try await BackendCoordinator.shared.withExclusiveResourceUpdate(for: .otzaria) {
                    acquiredResourceOwner = true
                    return try await OtzariaBootstrapAdapter.downloadAndInstallManagedDatabase(
                        expectedRelease: release,
                        mode: mode,
                        beforePromotion: {
                            try self.validateContext(selection: selection, manifest: manifest)
                            // Promotion/activation/rollback is one non-cancellable commit.
                            self.canCancel = false
                        }
                    ) { [weak self] update in
                        Task { @MainActor [weak self] in
                            guard let self, self.isInstalling else { return }
                            self.progress = update
                        }
                    }
                }
                let (_, committed) = try installationContext()
                guard committed.releaseID == result.release.id,
                      committed.archiveDigest == result.release.archiveDigest,
                      committed.archiveCompressedSize == result.release.compressedSize else {
                    throw OtzariaLibraryUpdatePolicy.UpdateError.unverifiedInstallation
                }
                installedTag = committed.releaseTag
                availableRelease = nil
                checkedManifest = committed
                checkedSelection = OtzariaDatabaseAccessController.shared.selectionObservation()
                status = .installed
            } catch is CancellationError {
                status = .cancelled
            } catch let error as OtzariaDatabaseBootstrapError {
                if case .cancelled = error {
                    status = .cancelled
                } else {
                    errorMessage = error.localizedDescription
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

```
