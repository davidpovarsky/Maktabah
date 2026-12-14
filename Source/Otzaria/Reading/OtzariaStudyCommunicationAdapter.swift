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
