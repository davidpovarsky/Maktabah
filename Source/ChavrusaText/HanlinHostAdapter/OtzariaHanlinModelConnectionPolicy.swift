#if os(iOS)
import Foundation
import HanlinChatCore
import HanlinHostContracts

/// The original native connection validator, shared without importing the
/// scene-bound conversation/session into an extension.
enum OtzariaHanlinModelConnectionPolicy {
    static func configuration(endpoint: String, modelID: String, credential: String) throws -> HanlinChatModelConfiguration {
        let model = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: endpoint.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "https", let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              !model.isEmpty, model.utf8.count <= 128, !credential.isEmpty, credential.utf8.count <= 4_096 else {
            throw HanlinHostError.invalidArguments
        }
        return .init(modelID: model, company: "OPENAI", apiType: "OpenAI", endpoint: url,
                     apiKey: credential, supportsToolUse: true)
    }
}
#endif
