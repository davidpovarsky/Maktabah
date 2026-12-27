#if os(iOS) || MAKTABAH_SHARE_INPUT_TESTS
import Foundation
import UniformTypeIdentifiers

@MainActor
enum MaayanotExtensionInputLoader {
    static func load(from context: NSExtensionContext) async throws -> MaayanotSharedInput {
        try await load(items: (context.inputItems as? [NSExtensionItem]) ?? [])
    }

    /// The whole window waits for this. One attachment that fails or never
    /// answers must not hide the others, so each gets a bounded time.
    static func load(items: [NSExtensionItem], patience: Duration = .seconds(5)) async throws -> MaayanotSharedInput {
        var failure: Error?
        func read(_ provider: NSItemProvider, type: String) async throws -> MaayanotSharedInput? {
            do { return try await load(provider, type: type, patience: patience) }
            catch MaayanotShareInputError.tooLarge { throw MaayanotShareInputError.tooLarge }
            catch {
                try Task.checkCancellation()
                failure = failure ?? error
                return nil
            }
        }
        let providers = items.flatMap { $0.attachments ?? [] }
        guard providers.count <= MaayanotSharedInput.maximumAttachments else {
            throw MaayanotShareInputError.tooLarge
        }

        // Safari provides the actual selected text through its documented
        // JavaScript preprocessing item; do not replace selection with page URL.
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.propertyList.identifier) {
            if let payload = try await read(provider, type: UTType.propertyList.identifier),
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
               let payload = try await read(provider, type: UTType.plainText.identifier) {
                bytes += payload.text.utf8.count
                guard bytes <= MaayanotSharedInput.maximumTextBytes else { throw MaayanotShareInputError.tooLarge }
                if !payload.text.isEmpty { texts.append(payload.text) }
            } else if sourceURL == nil,
                      provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
                      let payload = try await read(provider, type: UTType.url.identifier) {
                sourceURL = payload.sourceURL
            }
        }
        if texts.isEmpty {
            texts = items.compactMap { $0.attributedContentText?.string }.filter { !$0.isEmpty }
        }
        let title = items.compactMap { $0.attributedTitle?.string }.first
        guard !texts.isEmpty || sourceURL != nil || title != nil else {
            throw failure ?? MaayanotShareInputError.unsupported
        }
        return try .validated(text: texts.joined(separator: "\n\n"), title: title, url: sourceURL)
    }

    private static func load(_ provider: NSItemProvider, type: String, patience: Duration) async throws -> MaayanotSharedInput? {
        let token = MaayanotItemProviderToken<MaayanotSharedInput?>()
        let limit = Task {
            try await Task.sleep(for: patience)
            token.finish(.failure(URLError(.timedOut)))
        }
        defer { limit.cancel() }
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<MaayanotSharedInput?, Error>) in
                token.install(continuation)
                let completion: @Sendable (NSSecureCoding?, Error?) -> Void = { item, error in
                    if let error { token.finish(.failure(error)); return }
                    do {
                        let payload: MaayanotSharedInput?
                        if type == UTType.propertyList.identifier, let values = item as? [String: Any] {
                            payload = try MaayanotSharedInput.javascript(values)
                        } else if type == UTType.url.identifier {
                            let url = (item as? URL) ?? (item as? String).flatMap(URL.init(string:))
                            payload = try MaayanotSharedInput.validated(text: "", url: url)
                        } else if let string = item as? String {
                            payload = try MaayanotSharedInput.validated(text: string)
                        } else if let data = item as? Data {
                            guard data.count <= MaayanotSharedInput.maximumTextBytes else {
                                throw MaayanotShareInputError.tooLarge
                            }
                            guard let string = String(data: data, encoding: .utf8) else {
                                throw MaayanotShareInputError.unsupported
                            }
                            payload = try MaayanotSharedInput.validated(text: string)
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
                        if let object = object as? NSString { completion(object, nil); return }
                        // Text that an app shares as a plain string arrives here as an object, not as the text's bytes,
                        // and `loadObject` cannot read it: "Find Source" opened empty, with an error.
                        provider.loadItem(forTypeIdentifier: type, options: nil) { item, itemError in
                            completion(item, item == nil ? itemError ?? error : nil)
                        }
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
