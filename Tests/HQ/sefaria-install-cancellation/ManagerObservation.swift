
// Appended to the byte-identical original manager only in the compiled fixture.
// These getters expose its existing Task; they neither create nor mutate one.
extension SefariaPackageManager {
    func hqActiveInstall() -> Task<Void, Error>? { activeInstall?.task }
}
