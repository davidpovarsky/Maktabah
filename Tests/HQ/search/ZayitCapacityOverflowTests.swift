import Foundation
#if canImport(Glibc)
import Glibc
#else
import Darwin
#endif

/// One invocation per case lets the runner retain an original overflow crash
/// without aborting the remaining independent cases. No disk data is allocated.
@main
enum ZayitCapacityOverflowTests {
    static func main() {
        let values = Array(CommandLine.arguments.dropFirst())
        guard values.count == 3, let extracted = Int64(values[0]),
              let partial = Int64(values[1]) else { exit(2) }
        let strings = values[2].split(separator: ",")
        let parts = strings.compactMap { Int64($0) }
        guard parts.count == strings.count else { exit(2) }
        print(ZayitInstallCapacityPolicy.requiredBytes(
            extractedBytes: extracted, packagedPartBytes: parts, currentPartialBytes: partial))
    }
}
