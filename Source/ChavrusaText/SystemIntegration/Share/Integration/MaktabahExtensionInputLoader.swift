#if os(iOS)
import Foundation
import UniformTypeIdentifiers

@MainActor
enum MaktabahExtensionInputLoader {
    static func load(from context: NSExtensionContext) async throws -> MaktabahSharedInput {
        let items = (context.inputItems as? [NSExtensionItem]) ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        guard providers.count <= MaktabahSharedInput.maximumAttachments else {
            throw MaktabahShareInputError.tooLarge
        }

        // Safari provides the actual selected text through its documented
        // JavaScript preprocessing item; do not replace selection with page URL.
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.propertyList.identifier) {
            if let payload = try await load(provider, type: UTType.propertyList.identifier),
               !payload.text.isEmpty || payload.title != nil || payload.sourceURL != nil {
                return payload
            }
        }

        var texts: [String] = []
        var sourceURL: URL?
        var bytes = 0
        for provider in providers {
            try Task.checkCancellation()
            if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
               let payload = try await load(provider, type: UTType.plainText.identifier) {
                bytes += payload.text.utf8.count
                guard bytes <= MaktabahSharedInput.maximumTextBytes else { throw MaktabahShareInputError.tooLarge }
                if !payload.text.isEmpty { texts.append(payload.text) }
            }
            // One provider can supply both the selected text and its citation.
            // Keep the first usable URL even when the text came from that provider.
            if sourceURL == nil, provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                try Task.checkCancellation()
                do {
                    sourceURL = try await load(provider, type: UTType.url.identifier)?.sourceURL
                } catch {
                    try Task.checkCancellation()
                    if error is CancellationError || texts.isEmpty { throw error }
                    // A failed optional URL representation must not discard a valid quote.
                }
            }
        }
        try Task.checkCancellation()
        if texts.isEmpty {
            texts = items.compactMap { $0.attributedContentText?.string }.filter { !$0.isEmpty }
        }
        let title = items.compactMap { $0.attributedTitle?.string }.first
        guard !texts.isEmpty || sourceURL != nil || title != nil else { throw MaktabahShareInputError.unsupported }
        return try .validated(text: texts.joined(separator: "\n\n"), title: title, url: sourceURL)
    }

    private static func load(_ provider: NSItemProvider, type: String) async throws -> MaktabahSharedInput? {
        let token = MaktabahItemProviderToken<MaktabahSharedInput?>()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<MaktabahSharedInput?, Error>) in
                token.install(continuation)
                let completion: @Sendable (NSSecureCoding?, Error?) -> Void = { item, error in
                    if let error { token.finish(.failure(error)); return }
                    do {
                        let payload: MaktabahSharedInput?
                        if type == UTType.propertyList.identifier, let values = item as? [String: Any] {
                            payload = try MaktabahSharedInput.javascript(values)
                        } else if type == UTType.url.identifier {
                            let url = (item as? URL) ?? (item as? String).flatMap(URL.init(string:))
                            payload = try MaktabahSharedInput.validated(text: "", url: url)
                        } else if let string = item as? String {
                            payload = try MaktabahSharedInput.validated(text: string)
                        } else if let data = item as? Data {
                            guard data.count <= MaktabahSharedInput.maximumTextBytes else {
                                throw MaktabahShareInputError.tooLarge
                            }
                            guard let string = String(data: data, encoding: .utf8) else {
                                throw MaktabahShareInputError.unsupported
                            }
                            payload = try MaktabahSharedInput.validated(text: string)
                        } else {
                            payload = nil
                        }
                        token.finish(.success(payload))
                    } catch {
                        token.finish(.failure(error))
                    }
                }
                if type == UTType.plainText.identifier, provider.canLoadObject(ofClass: NSString.self) {
                    let progress = provider.loadObject(ofClass: NSString.self) { object, error in
                        completion(object as? NSString, error)
                    }
                    token.install(progress)
                } else if type == UTType.url.identifier, provider.canLoadObject(ofClass: NSURL.self) {
                    let progress = provider.loadObject(ofClass: NSURL.self) { object, error in
                        completion(object as? NSURL, error)
                    }
                    token.install(progress)
                } else {
                    // Safari's documented preprocessing contract supplies an
                    // NSDictionary property list through the coercing interface.
                    // It has no Progress; cancellation ignores its late callback.
                    provider.loadItem(forTypeIdentifier: type, options: nil, completionHandler: completion)
                }
            }
        } onCancel: {
            token.cancel()
        }
    }
}
#endif
