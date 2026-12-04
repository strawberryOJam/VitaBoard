import CoreGraphics
import Foundation

public struct BubbleSlotGeometry: Equatable, Sendable {
    public let index: Int
    public let page: Int
    public let slotInPage: Int
    public let row: Int
    public let column: Int
    public let position: CGPoint      // In page-local top-left screen coordinates
}

public struct VitaGridMetrics: Equatable, Sendable {
    public let viewportSize: CGSize
    public let pattern: GridPattern
    public let bubbleDiameter: CGFloat
    public let bubbleRadius: CGFloat
    public let colPitch: CGFloat
    public let rowPitch: CGFloat
    public let centerX: CGFloat
    public let centerY: CGFloat
    public let pageHeight: CGFloat
    public let labelFontSize: CGFloat
    public let labelGap: CGFloat
    public let dotOriginX: CGFloat
    public let dotSpacing: CGFloat
    public let dotRadius: CGFloat

    public init(viewportSize: CGSize, settings: VitaSettingsSnapshot) {
        self.viewportSize = viewportSize
        self.pattern = settings.gridPattern

        let w = max(viewportSize.width, 320)
        let h = max(viewportSize.height, 240)
        let rowCounts = pattern.rowCounts
        let numRows = rowCounts.count
        let maxCols = pattern.maxColumns

        // Calibrated for both 16:9 (1920x1080) and 16:10 (3024x1964) displays:
        // In 4-5-4-5-4 mode, bubble diameter is ~10.9% of viewport height (clamped for narrow widths).
        let patternScale: CGFloat = switch pattern {
        case .vita22: 1.00
        case .vitaClassic10: 1.32
        case .dense27: 0.90
        }
        let baseDiam = min(h * 0.109, w * 0.089) * patternScale * CGFloat(settings.bubbleSizeScale)
        self.bubbleDiameter = max(36, baseDiam)
        self.bubbleRadius = self.bubbleDiameter * 0.5

        // Horizontal column pitch matches ~2.78x bubble diameter, clamped so 5-bubble rows stay cleanly within margins.
        let idealColPitch = self.bubbleDiameter * 2.78
        let maxUsableWidth = w * 0.80
        let clampedColPitch = maxCols > 1 ? min(idealColPitch, maxUsableWidth / CGFloat(maxCols - 1)) : 0
        self.colPitch = clampedColPitch * CGFloat(settings.horizontalSpread)

        // Vertical row pitch spans ~70% of viewport height across 5 rows (4 intervals = 0.175 * H).
        let idealRowPitch: CGFloat = numRows > 1 ? (h * 0.702) / CGFloat(numRows - 1) : 0
        self.rowPitch = idealRowPitch * CGFloat(settings.verticalSpread)

        self.centerX = w * 0.5
        self.centerY = h * (0.482 + CGFloat(settings.verticalOffset))
        self.pageHeight = h

        // Scale typography smoothly relative to 1080pt reference height
        let heightScale = max(0.72, min(1.35, h / 1080.0))
        self.labelFontSize = CGFloat(settings.labelFontSize) * heightScale
        self.labelGap = CGFloat(settings.labelGap) * heightScale

        // Left-edge vertical page indicator column
        self.dotOriginX = max(24.0, w * 0.0155)
        self.dotSpacing = max(20.0, h * 0.025)
        self.dotRadius = max(4.2, h * 0.0046)
    }

    public func pageCount(for itemCount: Int) -> Int {
        guard itemCount > 0 else { return 1 }
        let perPage = max(1, pattern.itemsPerPage)
        return (itemCount + perPage - 1) / perPage
    }

    public func slotPosition(slotInPage: Int) -> (row: Int, col: Int, point: CGPoint) {
        let rowCounts = pattern.rowCounts
        var remaining = slotInPage
        var targetRow = 0
        var targetCol = 0

        for (r, count) in rowCounts.enumerated() {
            if remaining < count {
                targetRow = r
                targetCol = remaining
                break
            }
            remaining -= count
            targetRow = r
            targetCol = max(0, count - 1)
        }

        let countInRow = rowCounts[targetRow]
        let numRows = rowCounts.count
        let xOffset = (CGFloat(targetCol) - CGFloat(countInRow - 1) * 0.5) * colPitch
        let yOffset = (CGFloat(targetRow) - CGFloat(numRows - 1) * 0.5) * rowPitch
        return (targetRow, targetCol, CGPoint(x: centerX + xOffset, y: centerY + yOffset))
    }

    public func geometry(forGlobalIndex index: Int) -> BubbleSlotGeometry {
        let perPage = max(1, pattern.itemsPerPage)
        let page = index / perPage
        let slot = index % perPage
        let (row, col, pt) = slotPosition(slotInPage: slot)
        return BubbleSlotGeometry(
            index: index,
            page: page,
            slotInPage: slot,
            row: row,
            column: col,
            position: pt
        )
    }

    public func dotCenter(pageIndex: Int, totalPages: Int) -> CGPoint {
        let y = centerY + (CGFloat(pageIndex) - CGFloat(totalPages - 1) * 0.5) * dotSpacing
        return CGPoint(x: dotOriginX, y: y)
    }

    /// Finds the nearest slot index on `page` to `screenPoint` (used for live drag-and-drop reordering).
    public func nearestIndex(to screenPoint: CGPoint, onPage page: Int, totalItems: Int) -> Int? {
        guard totalItems > 0 else { return nil }
        let perPage = max(1, pattern.itemsPerPage)
        let pageStart = page * perPage
        guard pageStart < totalItems else { return totalItems - 1 }
        let pageEnd = min(totalItems, pageStart + perPage)

        var bestIndex = pageStart
        var bestDistSq = CGFloat.greatestFiniteMagnitude

        for idx in pageStart..<pageEnd {
            let slot = idx - pageStart
            let (_, _, pos) = slotPosition(slotInPage: slot)
            let dx = screenPoint.x - pos.x
            let dy = screenPoint.y - pos.y
            let distSq = dx * dx + dy * dy
            if distSq < bestDistSq {
                bestDistSq = distSq
                bestIndex = idx
            }
        }
        return bestIndex
    }

    /// Hit-tests the left-edge page indicator dots.
    public func hitTestDot(at point: CGPoint, totalPages: Int) -> Int? {
        guard totalPages > 1 else { return nil }
        let hitRadius = max(14.0, dotSpacing * 0.48)
        for p in 0..<totalPages {
            let center = dotCenter(pageIndex: p, totalPages: totalPages)
            let dx = point.x - center.x
            let dy = point.y - center.y
            if dx * dx + dy * dy <= hitRadius * hitRadius {
                return p
            }
        }
        return nil
    }
}
