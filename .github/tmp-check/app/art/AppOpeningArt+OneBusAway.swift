#if os(iOS)
import UIKit

extension AppOpeningArt {
    /// The train, the bus and the tram come in from the right and stop side by side, as at a station.
    static var oneBusAway: Self {
        .init(name: text(hebrew: "OneBusAway ישראל", other: "OneBusAway"), ink: .black, launch: .init(opening: 0x78aa36),
              paper: [.init(opening: 0x78aa36), .init(opening: 0x78aa36)], seconds: 0.8) { canvas in
            let black = AppOpeningCanvas.Fill.colour(.black), white = AppOpeningCanvas.Fill.colour(.white)
            canvas.group({ _ in .at(x: -6, y: -90) }) { street in
                @MainActor func comes(_ index: Int, _ pieces: @MainActor (AppOpeningCanvas) -> Void) {
                    let late = Double(index) * 0.12
                    street.group({ .at(x: 620 * (1 - openingSpring(openingPart($0, late, late + 0.55)))) }, pieces)
                }
                comes(0) { train in
                    train.fill(.box(33, 281, 137, 160, 26), black)
                    train.fill(.joined(.box(50, 296, 42, 34, 6), .box(111, 296, 42, 34, 6), .disc(102, 350, 15), .disc(62, 408, 12), .disc(141, 408, 12)), white)
                }
                comes(1) { bus in
                    bus.fill(.joined(.box(188, 290, 187, 192, 24), .box(194, 462, 50, 40, 12), .box(318, 462, 50, 40, 12)), black)
                    bus.fill(.joined(.box(223, 304, 114, 13), .box(200, 328, 76, 70), .box(285, 328, 76, 70), .box(200, 424, 46, 21), .box(316, 424, 46, 21)), white)
                }
                comes(2) { tram in
                    tram.line(.svg("M388 246V232H488V246M410 232L428 266M466 232L448 266"), black, width: 8)
                    tram.fill(.box(386, 262, 104, 172, 16), black)
                    tram.fill(.joined(.box(398, 278, 80, 16), .box(394, 302, 88, 84, 8), .disc(408, 412, 11), .disc(468, 412, 11)), white)
                }
                street.line(.svg("M20 507H492"), .colour(.init(opening: 0x2f4a0c)), width: 10) { openingEase(openingPart($0, 0, 0.3)) }
            }
        }
    }
}
#endif
