import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Exact source identity shared by rendering caches and source-indexed selections.
enum SourceTextIdentity {
    /// Source offsets require identical bytes, rather than Unicode equivalence.
    /// Compare contiguous storage without allocating another copy of a chapter.
    static func sameBytes(_ lhs: String, _ rhs: String) -> Bool {
        let matches: Bool? = lhs.utf8.withContiguousStorageIfAvailable { left -> Bool? in
            rhs.utf8.withContiguousStorageIfAvailable { right in
                guard left.count == right.count else { return false }
                guard !left.isEmpty else { return true }
                guard let leftBase = left.baseAddress, let rightBase = right.baseAddress else {
                    return left.elementsEqual(right)
                }
                if leftBase == rightBase { return true }
                return memcmp(leftBase, rightBase, left.count) == 0
            }
        } ?? nil
        return matches ?? lhs.utf8.elementsEqual(rhs.utf8)
    }
}
