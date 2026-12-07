
// Appended to the original update actor solely to control its scheduling after
// the original HTTP client has decoded a genuine loopback response. No original
// snapshot/update statement is changed. The ten-second bound fails visibly.
extension SefariaUpdateManager {
    func hqHoldActor() {
        HQEvents.mark("update-actor-held")
        let deadline = Date().addingTimeInterval(10)
        while !HQEvents.present("release-update-actor") {
            if Date() >= deadline { HQEvents.mark("update-actor-timeout"); return }
            Thread.sleep(forTimeInterval: 0.001)
        }
        HQEvents.mark("update-actor-released")
    }
}
