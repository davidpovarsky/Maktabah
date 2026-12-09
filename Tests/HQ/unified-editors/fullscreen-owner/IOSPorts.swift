// Typechecking boundaries only. The entire original iOS presentation host,
// including its original platform guard, is compiled against Apple's iOS SDK.
// SDK provider conditional branches are not activated by this port file.
import Foundation
enum BackendID { case otzaria }
struct Annotation { let id:Int?;let note:String? }
struct AnnotationLocalEditorSnapshot {}
@MainActor final class StudyWorkspaceNavigationAdapter {
    func mappingOwnershipObservation() -> StudyWorkspaceMappingObservation? { nil }
}
