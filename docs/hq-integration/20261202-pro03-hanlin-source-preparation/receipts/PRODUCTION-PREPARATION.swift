    /// An immutable comparison key from the SAME private native projector.
    /// This is neither an SDK Session nor a permission/navigation witness.
    fileprivate struct HanlinSourcePreparationIdentity: Equatable {
        let composition: ObjectIdentifier
        let sceneID: UIStableID
        let manager: ObjectIdentifier
        let nativeSession: ObjectIdentifier
        let lease: NativeNavigationAuthority.Lease
        let hanlinSceneID: UUID
        let publicBinding: ObjectIdentifier
        let source: HanlinSourceObservation
    }

    /// A one-way, source-only preparation across an ORIGINAL owner handoff.
    /// The caller must still join dismissal/native workers and use the existing
    /// issuer. Nothing here creates, closes, revives or authorizes a Session.
    @MainActor final class HanlinSourcePreparation {
        fileprivate let identity: HanlinSourcePreparationIdentity
        nonisolated private let observations: [NativeComponentSourceObservation]
        private let readCurrent: @MainActor (HanlinHostSession?) throws -> HanlinSourceObservation

        fileprivate init(identity: HanlinSourcePreparationIdentity,
                         observations: [NativeComponentSourceObservation],
                         readCurrent: @escaping @MainActor (HanlinHostSession?) throws -> HanlinSourceObservation) {
            self.identity = identity; self.observations = observations
            self.readCurrent = readCurrent
        }

        func validate(allowing session: HanlinHostSession? = nil) throws {
            do {
                try Task.checkCancellation()
                for observation in observations { try observation.validate() }
                let current = try readCurrent(session)
                for observation in observations { try observation.validate() }
                guard current == identity.source else { throw HanlinHostError.staleContext }
                try Task.checkCancellation()
            } catch {
                retire()
                throw error
            }
        }

        /// Deliberately compares initial identity only. A retired anchor can
        /// identify a NEW preparation after foreground recovery, but this method
        /// cannot validate either operand or make an old latch current again.
        func hasSameOriginalSource(as other: HanlinSourcePreparation) -> Bool {
            identity == other.identity
        }

        nonisolated func retire() {
            for observation in observations { observation.invalidate() }
        }

        deinit { retire() }
    }

    /// Capture BEFORE any drain/OAuth/foreground await. Only exact actual native
    /// associations and the existing private projector participate. The allowed
    /// Session, when present, must be the entire currently issued original value.
    func prepareHanlinSource(manager: iOSNavigationManager,
                             allowing allowed: HanlinHostSession? = nil) throws -> HanlinSourcePreparation {
        try Task.checkCancellation()
        let matches = scenes.filter { $0.value.managerID == ObjectIdentifier(manager) }
        guard matches.count == 1, let (sceneID, entry) = matches.first,
              entry.manager === manager, let publicBinding = entry.publicBinding,
              entry.hanlin?.session == allowed else { throw HanlinHostError.staleContext }
        let nativeSession = entry.session
        let managerID = entry.managerID, lease = entry.lease, hanlinSceneID = entry.hanlinSceneID
        let reader = manager.activeReaderViewModel

        // Reuse the ORIGINAL thread-safe one-shot latch. Register before every
        // callback below. These are passive original source reads, not a second
        // source projection: only hanlinSource() supplies the comparison value.
        // Do not observe studyChatPresentationID, readerInspectorVisible or the
        // replaceable project closure: their intentional owner dismissal is the
        // transition this preparation spans, and remains checked by readiness.
        let nativeSource = NativeComponentSourceObservation(
            publications: [manager.nativeModePresentationPublication]
        ) {
            _ = nativeSession.mounted; _ = nativeSession.foreground
            _ = manager.currentMode; _ = manager.activeTabId
            _ = manager.openTabs; _ = manager.selectedBook
            _ = reader?.currentBook; _ = reader?.currentLocator
            _ = reader?.currentDestination; _ = reader?.backendSection
            _ = reader?.backendRenderModel; _ = reader?.contentText
            _ = reader?.state; _ = reader?.selectedTextVersion
            _ = reader?.readerState.selectedRange
            _ = reader?.contentLoadCoordinator.currentRequestToken()
        }
        var observations = [nativeSource]
        var transferred = false
        defer {
            if !transferred { for observation in observations { observation.invalidate() } }
        }
        try nativeSource.validate()
        // The backend port is a callback. Arm native lifetime/source first, so
        // reentrant foreground or reader ABA inside that callback is terminal.
        // The original backend uses Combine, so Observation alone is not a
        // backend subscription. Keep its original generation/resource snapshot
        // comparison authoritative; do not advertise a nonexistent publisher.
        let initialBackend = try backend.currentBackendSnapshot()
        try nativeSource.validate()

        // Retain identities weakly; a preparation cannot keep a native owner,
        // manager or binding alive after its original scene has been replaced.
        let readCurrent: @MainActor (HanlinHostSession?) throws -> HanlinSourceObservation = {
            [weak self, weak manager, weak nativeSession, weak publicBinding] allowed in
            guard let self, let manager, let nativeSession, let publicBinding else {
                throw HanlinHostError.staleContext
            }
            @MainActor func originalRegistration() throws -> Registration {
                let matches = self.scenes.filter { $0.value.managerID == managerID }
                guard matches.count == 1, let current = self.scenes[sceneID],
                      current.managerID == managerID, current.manager === manager,
                      current.session === nativeSession, current.lease == lease,
                      current.hanlinSceneID == hanlinSceneID,
                      current.publicBinding === publicBinding,
                      current.hanlin?.session == allowed else { throw HanlinHostError.staleContext }
                return current
            }
            try Task.checkCancellation()
            let current = try originalRegistration()
            let result = try self.hanlinSource(sceneID: sceneID, entry: current,
                                              allowingHanlinSession: allowed?.id)
            _ = try originalRegistration()
            try Task.checkCancellation()
            return result
        }

        // The original workspace getter can reenter. The native latch is
        // already armed; recheck identities and latches after it returns.
        let initialObserved = try readCurrent(allowed)
        for observation in observations { try observation.validate() }
        guard let originalProjection = nativeSession.workspaceProjectionSource,
              originalProjection.isAuthoritative,
              let workspace = try originalProjection.read(), publicBinding.ownsSource(workspace),
              let mapping = workspace.mappingOwnershipObservation(),
              mapping.coverage == .liveNativeSetters, mapping.owner == managerID,
              mapping.scene == sceneID.rawValue else { throw HanlinHostError.staleContext }
        for observation in observations { try observation.validate() }
        let originalMapping = mapping.source
        let mappingLatch = NativeComponentSourceObservation { _ = originalMapping.event }
        observations.append(mappingLatch)
        for observation in observations { try observation.validate() }

        // Capture the FULL original observation only after both one-way latches
        // are armed. Re-read once through validate() to fence all native getters.
        let observed = try readCurrent(allowed)
        for observation in observations { try observation.validate() }
        guard observed == initialObserved, observed.backend == initialBackend,
              observed.source == ObjectIdentifier(originalMapping),
              observed.epoch == mapping.epoch,
              originalMapping.event.phase == .available,
              originalMapping.event.epoch == observed.epoch else { throw HanlinHostError.staleContext }
        let prepared = HanlinSourcePreparation(
            identity: .init(composition: ObjectIdentifier(self), sceneID: sceneID,
                manager: managerID, nativeSession: ObjectIdentifier(nativeSession), lease: lease,
                hanlinSceneID: hanlinSceneID, publicBinding: ObjectIdentifier(publicBinding), source: observed),
            observations: observations, readCurrent: readCurrent)
        try prepared.validate(allowing: allowed)
        transferred = true
        return prepared
    }

