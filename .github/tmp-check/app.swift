import SwiftUI
import UIKit
final class Probe: UIView {}
struct UIKitProbe: UIViewRepresentable { let id: Int; func makeUIView(context: Context) -> Probe { let v = Probe(); v.tag = 1000 + id; return v }; func updateUIView(_ v: Probe, context: Context) { v.tag = 1000 + id } }
@MainActor enum C { static let zoom = MaayanotReaderZoom(); static let window = ReaderMeetingWindow(); static var pos: ScrollPosition?; static var bodies = 0; static var heavy = 0; static let act = Act() }
@MainActor @Observable final class Act { var y: CGFloat = 0; var bump = 0 }
struct Heavy: View { let model: Act; let key: String; let f: () -> Void; var body: some View { let _ = { C.heavy += 1 }(); Text(key).frame(height: 20) } }
extension Heavy: @MainActor Equatable { static func == (a: Self, b: Self) -> Bool { a.model === b.model && a.key == b.key } }
struct Sheet: ViewModifier { @Bindable var window: ReaderMeetingWindow; func body(content: Content) -> some View { content.sheet(isPresented: $window.isPresented) { Text("open") } } }
struct Root: View {
  @State private var position = ScrollPosition()
  var body: some View {
    let _ = { C.bodies += 1 }()
    let bump = C.act.bump
    VStack {
      Heavy(model: C.act, key: "k") { _ = bump }.equatable()
      ScrollView { LazyVStack(spacing: 10) { ForEach(0..<200, id: \.self) { i in
        Color.blue.frame(width: 200, height: 100).modifier(MaayanotReaderZoomSource(id: "\(i)", zoom: C.zoom)).overlay { UIKitProbe(id: i) }
      } } }.scrollPosition($position).onChange(of: C.act.y) { _, y in position.scrollTo(y: y) }
    }.modifier(Sheet(window: C.window))
  }
}
@main struct CheckApp: App {
  var body: some Scene { WindowGroup { Root().task { await run() } } }
  func run() async {
    setvbuf(stdout, nil, _IONBF, 0)
    let w = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }.first!
    func compare(_ i: Int, _ n: String) { let a = C.zoom.ask("\(i)"); let v = w.viewWithTag(1000 + i); let b = v.map { $0.convert($0.bounds, to: nil) }; print(n, "card", i, "zoom", a as Any, "really", b as Any, a.map { x in b.map { abs(x.minY - $0.minY) < 1 && abs(x.minX - $0.minX) < 1 } ?? false } ?? (b == nil) ? "SAME" : "DIFFERENT") }
    try? await Task.sleep(for: .seconds(2)); compare(2, "start")
    C.act.y = 57; try? await Task.sleep(for: .seconds(1)); compare(2, "scrolled 57")
    C.act.y = 3000; try? await Task.sleep(for: .seconds(1)); compare(30, "scrolled 3000"); compare(2, "gone")
    C.act.y = 20; try? await Task.sleep(for: .seconds(1)); compare(2, "back"); print("cards kept", C.zoom.kept)
    let b = C.bodies, h = C.heavy
    C.window.isPresented = true; try? await Task.sleep(for: .seconds(2))
    print("sheet shown", w.rootViewController?.presentedViewController != nil, "reader redraws", C.bodies - b, "pane redraws", C.heavy - h)
    C.window.isPresented = false; try? await Task.sleep(for: .seconds(1))
    let b2 = C.bodies, h2 = C.heavy; C.act.bump += 1; try? await Task.sleep(for: .seconds(1))
    print("after a reader change: reader redraws", C.bodies - b2, "pane redraws", C.heavy - h2)
    print("DONE")
  }
}
