import Foundation

enum ZayitSearchExistingDatabaseProvider {
    static var currentURL: URL? {
        OtzariaMaayanotBridge.shared.databaseURL
    }
}
