import iTorahCommunicationKit

/// Value-only bridge from the original reader descriptor to the original SDK.
/// The descriptor does not prove a current reader, availability, or permission.
/// Its host must revalidate the original capture/view witness and action grant
/// before publishing or using the resulting anchor.
enum OtzariaStudyCommunicationAdapter {
    enum MappingError: Error {
        case invalidSource
        case invalidAnchor
    }

    static func sharedSource(
        from descriptor: OtzariaStudySourceDescriptor
    ) throws -> StudySharedSource {
        let source = StudySharedSource(
            contentEngineID: descriptor.contentEngineID,
            bookID: descriptor.bookID,
            editionID: descriptor.editionID,
            sourceVersion: descriptor.sourceVersion,
            contentHash: descriptor.contentHash
        )
        guard source.isValid else { throw MappingError.invalidSource }
        return source
    }

    static func anchor(
        from descriptor: OtzariaStudySourceDescriptor
    ) throws -> StudyShareAnchor {
        let anchor = StudyShareAnchor(
            source: try sharedSource(from: descriptor),
            locationID: descriptor.locationID,
            contentType: .text
        )
        // No caller-supplied range is accepted. The descriptor has no live
        // selection witness, so selection and other reader state stay absent.
        guard anchor.isValid else { throw MappingError.invalidAnchor }
        return anchor
    }
}

extension OtzariaStudyCommunicationAdapter {
    /// Map only the validated selection whose rendered bytes define this source.
    /// A value alone grants no authority to transmit it.
    static func selectionAnchor(from snapshot: OtzariaReaderStudySnapshot) throws -> StudyShareAnchor {
        guard let range = snapshot.selection, range.endUTF16 > range.startUTF16 else {
            throw MappingError.invalidAnchor
        }
        let descriptor = try OtzariaStudySourceDescriptor.validatingDTO(snapshot)
        let selection = StudyShareSelection(startUTF16: range.startUTF16, endUTF16: range.endUTF16,
                                            quoteHash: range.quoteSHA256)
        let result = StudyShareAnchor(source: try sharedSource(from: descriptor),
                                      locationID: descriptor.locationID, contentType: .text,
                                      selection: selection)
        guard result.isValid else { throw MappingError.invalidAnchor }
        return result
    }
}

#if os(iOS) && !MAKTABAH_EXTENSION
extension OtzariaReaderStudyViewWitness {
    /// Called only from an explicit selection share on an existing authorized room source.
    /// Room membership, rights and the share ID are checked again by canonical persist.
    @MainActor
    func publishSelection(in transport: StudySharingTransport, shareID: String,
                          authorize: @MainActor (StudyShareAnchor, String, String) throws -> Void)
        async throws -> StudyPublicationReceipt {
        guard transport.active, transport.sharingEnabled, let grant = transport.state,
              grant.localIdentity == grant.presenterID else { throw StudySharingFailure.sharingNotEnabled }
        let snapshot = try await revalidatedStudySnapshot()
        let anchor = try OtzariaStudyCommunicationAdapter.selectionAnchor(from: snapshot)
        try authorize(anchor, transport.roomID, shareID)
        try Task.checkCancellation()
        try perform {
            guard transport.active, transport.sharingEnabled,
                  let current = transport.state, current.presenterEpoch == grant.presenterEpoch,
                  current.localIdentity == grant.localIdentity, current.presenterID == grant.presenterID else {
                throw StudySharingFailure.sharingNotEnabled
            }
        }
        return try await transport.publish(anchor, shareID: shareID)
    }
}
#endif
