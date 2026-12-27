import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

package enum HighlightHitTolerance {
    package static let minimumTouchTarget: CGFloat = 44

    package static func slop(forExtentDimension dimension: CGFloat) -> CGFloat {
        let deficit = minimumTouchTarget - dimension
        guard deficit > 0 else { return 0 }
        return deficit / 2
    }

    package static func nearestHit(
        point: CGPoint,
        candidates: [(id: UUID, rect: CGRect)]
    ) -> UUID? {
        var bestID: UUID?
        var bestDistanceSquared = CGFloat.greatestFiniteMagnitude
        for candidate in candidates {
            let rect = candidate.rect
            guard rect.width > 0, rect.height > 0 else { continue }
            let expanded = rect.insetBy(
                dx: -slop(forExtentDimension: rect.width),
                dy: -slop(forExtentDimension: rect.height)
            )
            guard point.x >= expanded.minX, point.x <= expanded.maxX,
                  point.y >= expanded.minY, point.y <= expanded.maxY
            else { continue }
            let cx = rect.midX
            let cy = rect.midY
            let dx = point.x - cx
            let dy = point.y - cy
            let distanceSquared = dx * dx + dy * dy
            if distanceSquared < bestDistanceSquared {
                bestDistanceSquared = distanceSquared
                bestID = candidate.id
            }
        }
        return bestID
    }
}
