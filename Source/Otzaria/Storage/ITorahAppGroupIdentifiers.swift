/// Canonical identifiers shared by the original corpus and user-data owners.
/// Keeping the identifiers independent avoids importing corpus installation
/// and application lifecycle code into original storage clients.
enum ITorahAppGroupIdentifiers: Sendable {
    static let appGroupIdentifier = "group.com.itorah.shared"
    static let chavrusaTextAppGroupIdentifier = "group.com.itorah.maayanot"
}
