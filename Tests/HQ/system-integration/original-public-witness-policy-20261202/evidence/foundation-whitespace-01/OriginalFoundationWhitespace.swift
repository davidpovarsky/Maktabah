import Foundation
let values = (UInt32(0)...UInt32(0x10ffff)).compactMap { value -> UInt32? in
    guard let scalar = UnicodeScalar(value), CharacterSet.whitespacesAndNewlines.contains(scalar) else { return nil }
    return value
}
print(String(data: try JSONSerialization.data(withJSONObject: values), encoding: .utf8)!)
