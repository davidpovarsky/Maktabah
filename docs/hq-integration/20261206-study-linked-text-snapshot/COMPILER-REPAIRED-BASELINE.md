# Compiler-repaired original state baseline

The complete original baseline and snapshot files both failed against actual iOS27 simulator Swift6, real SwiftUI.View and @State, unchanged iOS conditional, with the unsupported TaskGroup capture diagnostic. Original-platform result SHA256:104ed737c772b68361845e17b4ff31fa6b1f8db24f5ae2b6b734aff4cda78477.

Independent product compiler repair1a6cbe79664c785b3000d321af12a35fdc98d8e3 is based on1e9a950f. Exactly three lines change: submit receives an explicit inout TaskGroup parameter and both existing call sites pass &group. Task operation, concurrency budget, provider order, iterator, cancellation and completion guards are unchanged. This independent commit contains no snapshot feature.

The matched state baseline is now that published compiler-repaired original state, SHA256e4a3cef59973aef2962b5521d06de4204f3b941540534b317d06d5356da78834. The candidate includes the identical compiler repair. The fixture and all preregistered assertions remain byte-identical to preparation01 (SHA25622aeba996c26ea6e7ae0be59ab9efd57142ec465e5b30cc2c70a335f64372adf). No original acceptance flag changed.

Preparation04 is pending actual original-platform compilation and the native state pair. Original noncompiling baselines are preserved as compiler failures with zero runtime, not relabeled as runtime evidence.
