import CoreGraphics
import Foundation

/// Describes a single GPU texture tile covering a sub-region of a decoded page bitmap.
public struct TextureTileSpec: Equatable, Sendable {
    public let column: Int
    public let row: Int
    /// Pixel region within the source page bitmap (top-left origin).
    public let pixelRect: CGRect
    /// Normalized `[0, 1]` region within the full page quad (top-left origin).
    public let normalizedRect: CGRect

    public init(column: Int, row: Int, pixelRect: CGRect, normalizedRect: CGRect) {
        self.column = column
        self.row = row
        self.pixelRect = pixelRect
        self.normalizedRect = normalizedRect
    }
}

/// Pure Swift GPU texture tiling planner that splits ultra-high-resolution pages
/// and tall webtoon strips (>16,384 px) into bounded `MTLTexture` tiles.
public enum TextureTilePlanner {
    /// Conservative default max GPU texture dimension for Apple Silicon / Metal 3 (16384 px).
    public static let defaultMaxTextureDimension: Int = 16384
    /// Preferred tile slice dimension when splitting oversized pages so uploads stay fast.
    public static let defaultTileDimension: Int = 4096

    /// Plans texture tiles for a bitmap of `(pixelWidth, pixelHeight)`.
    /// - If both dimensions fit within `maxTextureDimension`, returns a single full-page tile.
    /// - Otherwise slices along whichever axis exceeds `maxTextureDimension` using `tileDimension`
    ///   (clamped to `maxTextureDimension`).
    public static func planTiles(
        pixelWidth: Int,
        pixelHeight: Int,
        maxTextureDimension: Int = defaultMaxTextureDimension,
        preferredTileDimension: Int = defaultTileDimension
    ) -> [TextureTileSpec] {
        guard pixelWidth > 0, pixelHeight > 0 else {
            return []
        }

        let safeMaxDim = max(64, maxTextureDimension)
        if pixelWidth <= safeMaxDim && pixelHeight <= safeMaxDim {
            return [
                TextureTileSpec(
                    column: 0,
                    row: 0,
                    pixelRect: CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight),
                    normalizedRect: CGRect(x: 0, y: 0, width: 1, height: 1)
                )
            ]
        }

        let tileStep = max(64, min(safeMaxDim, preferredTileDimension))
        let stepX = pixelWidth > safeMaxDim ? tileStep : pixelWidth
        let stepY = pixelHeight > safeMaxDim ? tileStep : pixelHeight

        let columns = (pixelWidth + stepX - 1) / stepX
        let rows = (pixelHeight + stepY - 1) / stepY
        let fullW = Double(pixelWidth)
        let fullH = Double(pixelHeight)

        var tiles: [TextureTileSpec] = []
        tiles.reserveCapacity(columns * rows)

        for row in 0..<rows {
            let y = row * stepY
            let h = min(stepY, pixelHeight - y)
            for col in 0..<columns {
                let x = col * stepX
                let w = min(stepX, pixelWidth - x)

                let pixelRect = CGRect(x: x, y: y, width: w, height: h)
                let normalizedRect = CGRect(
                    x: Double(x) / fullW,
                    y: Double(y) / fullH,
                    width: Double(w) / fullW,
                    height: Double(h) / fullH
                )
                tiles.append(
                    TextureTileSpec(
                        column: col,
                        row: row,
                        pixelRect: pixelRect,
                        normalizedRect: normalizedRect
                    )
                )
            }
        }

        return tiles
    }
}
