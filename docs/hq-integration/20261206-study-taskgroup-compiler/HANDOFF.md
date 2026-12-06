# Original Study TaskGroup compiler compatibility repair

Separate product commit:1a6cbe79664c785b3000d321af12a35fdc98d8e3, parent1e9a950f83a04713496b15ff50b7a1798975c17c. Exactly three lines change in LibraryStudyLinkedTexts: explicit inout TaskGroup parameter on submit and both original call sites. Task body, iterator/order, budget3, completion guards and cancellation are unchanged. This branch does not include the snapshot behavior feature.

The original full baseline file and prior snapshot candidate both failed in Apple Swift6.4.0.34.1, Xcode27.0(27A266a), iOS27.0 simulator SDK. The original whole files, including #if os(iOS), SwiftUI.View and @State, were byte-exact. Only surrounding reader-publication and unused UI dependency declarations were explicit boundaries. Both reported the same unsupported region-based isolation checker pattern at the original captured TaskGroup. Complete original-platform result SHA256:104ed737c772b68361845e17b4ff31fa6b1f8db24f5ae2b6b734aff4cda78477.

**Toolchain qualification boundary:** the required app gate uses Xcode27.2(27B52), Swift6.4.2.1.9 and SDK27.2. The Mac1 diagnostic proves the27.0 compiler compatibility failure only; it does not establish a27.2 app defect. The build owner has been asked to compare original and repaired files on that exact toolchain when original capacity admission permits. No global Xcode selection or acceptance gate changed.

The repaired whole source SHA256 is e4a3cef59973aef2962b5521d06de4204f3b941540534b317d06d5356da78834. Native verification of the repair and separate snapshot-state assertions is pending; this publication alone grants neither.

The SOURCE-PACKET.tgz contains the immutable complete original inputs, reader/controller boundary, baseline and prior candidate. The original-platform command, unused UI declarations, full logs, original admission and closed lease are retained under full-view-compile03. Its lease44fd16cca74d37b6976032c0 closed17:48:19UTC with no runtime executed. The component diagnostic does not grant actual UIKit/SwiftUI rendering, app, Study22, SDK route or TestFlight acceptance.
