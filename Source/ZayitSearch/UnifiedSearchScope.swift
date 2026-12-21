import Foundation

enum UnifiedSearchScope: String, CaseIterable, Identifiable, Sendable {
    case exact
    case advanced
    case fuzzy
    case zayit

    var id: Self { self }

    init(_ mode: OtzariaSearchMode) {
        self = switch mode {
        case .exact: .exact
        case .advanced: .advanced
        case .fuzzy: .fuzzy
        }
    }

    var title: String {
        let name: MaayanotName = switch self {
        case .exact: .searchExact
        case .advanced: .searchAdvanced
        case .fuzzy: .searchFuzzy
        case .zayit: .zayit
        }
        return StudyWorkspaceText.appLanguage(name)
    }
}
