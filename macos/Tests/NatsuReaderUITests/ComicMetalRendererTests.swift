import AppKit
import CoreGraphics
import Foundation
import ImageIO
import Metal
@testable import NatsuCore
@testable import NatsuReaderUI
import XCTest

final class ComicMetalRendererTests: XCTestCase {
    func testMetalShaderPipelineCompilation() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal GPU device available in test environment.")
        }
        let pipeline = try ComicMetalShaders.makePipelineState(device: device, pixelFormat: .bgra8Unorm)
        XCTAssertNotNil(pipeline)
    }

    func testTextureCacheUploadEvictionAndZeroLeakedTextures() throws {
        guard let device = MTLCreateSystemDefaultDevice(),
              let cache = ComicTextureCache(device: device) else {
            throw XCTSkip("No Metal GPU device available in test environment.")
        }

        let pngData = try XCTUnwrap(makeTestPngData(width: 64, height: 96))
        let uploaded = cache.decodeAndUpload(data: pngData, pageIndex: 0)
        XCTAssertNotNil(uploaded)
        XCTAssertEqual(uploaded?.tiles.count, 1)

        // Verify disposal clears all GPU allocations cleanly
        cache.disposeAll()
        XCTAssertEqual(cache.activeTextureCount, 0)
        XCTAssertEqual(cache.estimatedGPUBytes, 0)
    }

    func testMetalViewAccessibilityProxiesAndPageAnnouncements() {
        let device = MTLCreateSystemDefaultDevice()
        let view = ComicMetalView(frame: CGRect(x: 0, y: 0, width: 900, height: 1200), device: device)
        XCTAssertEqual(view.accessibilityRole(), .scrollArea)
        XCTAssertEqual(view.accessibilityLabel(), "Comic Reader Canvas")

        let quad = SpreadQuadLayout(
            spreadIndex: 0,
            documentFrame: CGRect(x: 50, y: 82, width: 800, height: 1100),
            viewportFrame: CGRect(x: 50, y: 82, width: 800, height: 1100),
            pages: [
                PageQuadLayout(
                    pageIndex: 0,
                    spreadIndex: 0,
                    documentFrame: CGRect(x: 50, y: 82, width: 800, height: 1100),
                    viewportFrame: CGRect(x: 50, y: 82, width: 800, height: 1100),
                    naturalSize: CGSize(width: 1600, height: 2200)
                )
            ]
        )

        view.refreshAccessibilityChildren(from: [quad], totalPages: 24)
        let children = view.accessibilityChildren() as? [ComicPageAccessibilityElement]
        XCTAssertEqual(children?.count, 1)
        XCTAssertEqual(children?.first?.accessibilityRole(), .image)
        XCTAssertEqual(children?.first?.accessibilityLabel(), "Page 1 of 24")
    }

    private func makeTestPngData(width: Int, height: Int) -> Data? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }
        ctx.setFillColor(red: 0.9, green: 0.85, blue: 0.8, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = ctx.makeImage() else { return nil }

        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out as CFMutableData, "public.png" as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return out as Data
    }
}
