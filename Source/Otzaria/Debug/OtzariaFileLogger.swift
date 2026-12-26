import Foundation

/// A trace for development builds. It names books, places and taps, so a release
/// build neither writes it nor builds its messages.
final class OtzariaFileLogger: Sendable {
    static let shared = OtzariaFileLogger()

    /// Whether this build writes the trace. Tests read it to tell a release build.
    #if DEBUG
    static let isEnabled = true
    #else
    static let isEnabled = false
    #endif

    #if DEBUG
    private let file = OtzariaLogFile(name: "otzaria-reader.log", maximumBytes: 8 * 1024 * 1024)
    #endif

    private init() {}

    func log(_ message: @autoclosure () -> String) {
        #if DEBUG
        file.append(message())
        #endif
    }

    func clear() {
        #if DEBUG
        file.clear()
        #endif
    }
}

/// A log kept in Caches, which the Files app does not show. At its size limit
/// the older half is dropped.
final class OtzariaLogFile: @unchecked Sendable {
    let url: URL?
    private let maximumBytes: Int
    private let queue: DispatchQueue
    private let formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    init(name: String, maximumBytes: Int, directory: URL? = nil) {
        let parent = directory ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("OtzariaLogs", isDirectory: true)
        url = parent?.appendingPathComponent(name, isDirectory: false)
        self.maximumBytes = maximumBytes
        queue = DispatchQueue(label: "org.maayanot.otzaria.log.\(name)")
    }

    func append(_ message: String) {
        let date = Date()
        queue.async { [self] in
            guard let url else { return }
            let line = Data("\(formatter.string(from: date)) \(message)\n".utf8)
            let manager = FileManager.default
            do {
                try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                let size = (try? manager.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue
                guard let size else { return try line.write(to: url, options: .atomic) }
                guard size + line.count <= maximumBytes else {
                    let kept = try Data(contentsOf: url).suffix(maximumBytes / 2)
                    let start = kept.firstIndex(of: 10).map { kept.index(after: $0) } ?? kept.endIndex
                    return try (Data(kept[start...]) + line.suffix(maximumBytes / 2)).write(to: url, options: .atomic)
                }
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: line)
            } catch {
                NSLog("%@", "[OtzariaLog] write failed: \((error as NSError).domain) \((error as NSError).code)")
            }
        }
    }

    func readText() -> String {
        queue.sync {
            guard let url, let data = try? Data(contentsOf: url) else { return "" }
            return String(decoding: data, as: UTF8.self)
        }
    }

    func clear() {
        queue.async { [self] in
            if let url { try? FileManager.default.removeItem(at: url) }
        }
    }
}

/// Earlier builds kept both logs in Documents, where the Files app shows them.
enum OtzariaLegacyLogCleanup {
    static let completedKey = "otzaria.legacyLogsRemoved.v1"

    static func runOnce(defaults: UserDefaults = .standard, documents: URL? = nil) {
        guard !defaults.bool(forKey: completedKey),
              let documents = documents ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        else { return }
        let manager = FileManager.default
        let folder = documents.appendingPathComponent("OtzariaLogs", isDirectory: true)
        var finished = true
        for name in ["otzaria-reader.log", "otzaria-index.log"] {
            let file = folder.appendingPathComponent(name, isDirectory: false)
            guard manager.fileExists(atPath: file.path) else { continue }
            do { try manager.removeItem(at: file) } catch { finished = false }
        }
        // rmdir removes a folder only when nothing at all is left in it.
        _ = rmdir(folder.path)
        if finished { defaults.set(true, forKey: completedKey) }
    }
}
