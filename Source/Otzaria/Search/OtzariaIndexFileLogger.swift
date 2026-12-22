import Foundation
#if canImport(Darwin)
import Darwin
#endif

/// Unlike the reader trace, this log is also written in release builds, so it
/// stays in Caches, is capped, and keeps file names without their folders.
enum OtzariaIndexFileLogger {
    private static let file = OtzariaLogFile(name: "otzaria-index.log", maximumBytes: 2 * 1024 * 1024)

    static func log(_ message: String) {
        write(message)
    }

    static func logError(_ message: String, error: Error) {
        write("\(message) errorType=\(type(of: error)) localizedDescription=\(error.localizedDescription) description=\(String(describing: error))")
    }

    static func logFileURL() -> URL? { file.url }

    static func readLogText() -> String { file.readText() }

    static func clearLog() { file.clear() }

    /// Keeps a file's name and drops the folders that lead to it.
    static func withoutPaths(_ text: String) -> String {
        text.replacingOccurrences(
            of: #"(?:file://)?/(?:private|var|Users|Volumes|tmp)/(?:[^/\n"',;=]+/)*"#,
            with: "", options: .regularExpression)
    }

    static var memoryFootprint: String {
        #if canImport(Darwin)
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size
        )
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        if result == KERN_SUCCESS {
            return String(info.phys_footprint)
        }
        #endif
        return "unavailable"
    }

    private static func write(_ message: String) {
        let message = withoutPaths(message)
        let thread = Thread.isMainThread ? "main" : "background"
        NSLog("%@", "[OtzariaIndex] \(message)")
        file.append("pid=\(ProcessInfo.processInfo.processIdentifier) thread=\(thread) \(message)")
    }
}
