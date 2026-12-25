#if os(iOS)
import UIKit

extension AppOpeningArt {
    /// Not at launch: once signing in has succeeded. The person appears, and the cloud closes around them.
    static var signedIn: Self {
        .init(plays: .whenAsked, name: text(hebrew: "מחובר", other: "Signed in"), launch: .init(opening: 0x57baf3),
              paper: [.init(opening: 0x6fdcf6), .init(opening: 0x3f97f0)], seconds: 0.9) { canvas in
            let person = CGPath.joined(.disc(258, 239, 54), .svg("M160 394C160 350 200 314 258 314C316 314 356 350 356 394Z"))
            canvas.fill(person, .colour(.white), around: .init(x: 258, y: 300)) { t in
                .at(scale: 0.7 + 0.3 * openingSpring(openingPart(t, 0, 0.35)), opacity: openingEase(openingPart(t, 0, 0.3)))
            }
            let cloud = AppOpeningCanvas.Fill.colour(.init(opening: 0xeef7ff))
            for (x, y, r, from) in [(124.0, 309.0, 85.0, 0.24), (160, 222, 67, 0.32), (285, 214, 114, 0.4), (386, 306, 88, 0.5)] {
                canvas.fill(.disc(x, y, r), cloud, around: .init(x: x, y: y)) { .at(scale: openingSpring(openingPart($0, from, from + 0.36))) }
            }
            canvas.fill(.box(124, 250, 262, 144), cloud, around: .init(x: 256, y: 394)) { .at(scale: openingEase(openingPart($0, 0.36, 0.7))) }
            canvas.fill(person, .colour(.init(opening: 0x4fa9ef))) { .at(opacity: openingPart($0, 0.38, 0.62)) }
        }
    }
}
#endif
