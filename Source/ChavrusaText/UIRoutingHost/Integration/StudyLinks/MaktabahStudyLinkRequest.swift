import Foundation
import TorahLibraryKit

/// An untrusted external request decoded by the original Hanlin codec.
/// Keeping the URL and complete original value does not grant source access,
/// select a library, or import the sender's request ID as a local authority.
struct MaktabahStudyLinkRequest: Sendable {
    let originalURL: URL
    let original: TorahStudyDeepLink

    static func recognizes(_ url: URL, scheme: String) -> Bool {
        url.scheme?.lowercased() == scheme && url.host?.lowercased() == "study"
    }

    static func decode(_ url: URL, scheme: String) throws -> Self {
        guard recognizes(url, scheme: scheme),
              ["maktabah", "maktabah-debug"].contains(scheme),
              url.absoluteString.utf8.count <= 262_144,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.user == nil, components.password == nil, components.port == nil,
              components.path.isEmpty, components.fragment == nil,
              let items = components.queryItems else {
            throw MaktabahStudyLinkFailure.malformed
        }
        let names: Set<String> = ["action", "provider", "corpus", "generation", "work",
            "pos_kind", "pos_val", "version", "edition", "title", "highlight", "req_id"]
        var seen = Set<String>()
        for item in items {
            // The original codec deliberately takes the first matching query
            // field. Reject ambiguous/future identity fields at this boundary
            // instead of dropping a second value or an unsupported identity.
            guard names.contains(item.name), seen.insert(item.name).inserted,
                  let value = item.value,
                  value.utf8.count <= (item.name == "highlight" ? 131_072 : 16_384) else {
                throw MaktabahStudyLinkFailure.malformed
            }
        }
        // The original codec accepts the production scheme. Debug is an app
        // transport alias only: do not reproduce its field parsing here.
        components.scheme = "maktabah"
        guard let codecURL = components.url,
              let original = TorahStudyDeepLink.parse(url: codecURL) else {
            throw MaktabahStudyLinkFailure.malformed
        }
        return Self(originalURL: url, original: original)
    }

    static func sameBytes(_ lhs: String, _ rhs: String) -> Bool {
        lhs.utf8.elementsEqual(rhs.utf8)
    }
}

enum MaktabahStudyLinkFailure: String, Error, Sendable, LocalizedError {
    case malformed
    case unsupportedAction
    case unsupportedProvider
    case unsupportedCorpus
    case unsupportedGeneration
    case unsupportedVersion
    case unsupportedEdition
    case unsupportedPosition
    case sourceNotFound
    case ambiguousSource
    case sourceChanged
    case platformUnavailable

    var code: String { "study_link_" + rawValue }

    var errorDescription: String? {
        switch self {
        case .unsupportedGeneration, .unsupportedVersion, .unsupportedEdition:
            return NSLocalizedString("This link identifies a library generation, version, or edition that this reader cannot verify. Open the source in its original app.", comment: "A study link must not silently change its source edition")
        case .unsupportedProvider, .unsupportedCorpus, .unsupportedPosition, .unsupportedAction:
            return NSLocalizedString("This study source is not supported by the selected reader.", comment: "Unsupported original study link identity or operation")
        case .sourceNotFound, .ambiguousSource:
            return NSLocalizedString("The exact study source could not be found in the selected library.", comment: "Do not guess a book from a study link title")
        case .sourceChanged:
            return NSLocalizedString("The library or window changed before this source could be opened. Open the link again.", comment: "Study link source lifetime changed")
        case .platformUnavailable:
            return NSLocalizedString("This version of the Mac reader cannot verify and open this study source. Open it in the supported Otzaria app.", comment: "The original Mac provider has no verified external study route")
        case .malformed:
            return NSLocalizedString("This study link is incomplete or contains unsupported information.", comment: "Malformed or ambiguous external study link")
        }
    }
}
