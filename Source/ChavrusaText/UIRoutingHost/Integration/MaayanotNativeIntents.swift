#if os(iOS)
import AppIntents
import ChavrusaUIRoutingHost

/// App-bundle metadata association. Existing WidgetKit intents are untouched.
struct MaayanotNativeIntents: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { [ChavrusaRoutingIntents.self] }
}
#endif
