import Foundation
enum OtzariaDataProfileRegistry { static let productionID = "production" }
@main enum ZayitIndexVersionAdmission {
 enum Failure: Error { case checkFailed }
 struct Variant: Decodable { let name: String; let folder: String; let expected: Bool }
 struct Check: Encodable { let name: String; let passed: Bool; let observedAllowed: Bool }
 static func main() throws {
  let a = CommandLine.arguments
  let variants = try JSONDecoder().decode([Variant].self, from: Data(contentsOf: URL(fileURLWithPath:a[1])))
  var checks:[Check] = []
  for v in variants {
   let f=URL(fileURLWithPath:v.folder,isDirectory:true)
   var managed=false
   do { _=try ZayitSearchDataValidator.managedPaths(seforimDB:f.appendingPathComponent("seforim.db"),lexicalDB:f.appendingPathComponent("lexical.db"),indexDirectory:f.appendingPathComponent("zayit-search-index"));managed=true } catch {}
   checks.append(.init(name:v.name+"/managed",passed:managed==v.expected,observedAllowed:managed))
   var imported=false
   do { _=try ZayitSearchDataValidator.paths(in:f);imported=true } catch {}
   checks.append(.init(name:v.name+"/manual",passed:imported==v.expected,observedAllowed:imported))
  }
  checks.append(.init(name:"managed and generic schema3",passed:ZayitSearchArtifactManifest.currentIndexSchemaVersion==3 && ZayitSearchDataValidator.currentIndexSchemaVersion==3,observedAllowed:true))
  let encoder=JSONEncoder();encoder.outputFormatting=[.prettyPrinted,.sortedKeys]
  try encoder.encode(checks).write(to:URL(fileURLWithPath:a[2]))
  guard checks.allSatisfy(\.passed) else { throw Failure.checkFailed }
  print("PASS \(checks.count) original Swift metadata admission checks")
 }
}
