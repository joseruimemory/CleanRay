import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import CleanRayCore

final class CleanEngineTests: XCTestCase {
    private func makeJPEGWithSensitiveMetadata() throws -> URL {
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(data: nil, width: 160, height: 120, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.setFillColor(CGColor(colorSpace: cs, components: [0.3, 0.55, 0.72, 1.0])!)
        ctx.fill(CGRect(x: 0, y: 0, width: 160, height: 120))
        let img = ctx.makeImage()!

        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("cleanray-dirty-\(UUID().uuidString).jpg")
        let dest = CGImageDestinationCreateWithURL(tmp as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        let metadata: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.9,
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 41.1579,
                kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 8.6291,
                kCGImagePropertyGPSLongitudeRef: "W"
            ],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifUserComment: "Private location note",
                kCGImagePropertyExifLensModel: "iPhone 16 Pro back triple camera"
            ],
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "Apple",
                kCGImagePropertyTIFFModel: "iPhone 16 Pro"
            ]
        ]
        CGImageDestinationAddImage(dest, img, metadata as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return tmp
    }

    func testStripsAllGPSExifAndPreservesTimestamp() throws {
        let dirtyURL = try makeJPEGWithSensitiveMetadata()
        let outDir = FileManager.default.temporaryDirectory.appendingPathComponent("cleanray-out-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: dirtyURL)
            try? FileManager.default.removeItem(at: outDir)
        }

        // Define data de modificação conhecida no passado
        let pastDate = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes([.modificationDate: pastDate], ofItemAtPath: dirtyURL.path)

        let beforeAudit = CleanEngine.auditMetadata(at: dirtyURL)
        XCTAssertTrue(beforeAudit.hasGPS)
        XCTAssertGreaterThan(beforeAudit.exifTagCount, 0)

        let res = try CleanEngine.clean(
            url: dirtyURL,
            options: CleanOptions(format: .jpeg, stripMetadata: true, preserveTimestamps: true),
            outputDirectory: outDir
        )

        let afterAudit = CleanEngine.auditMetadata(at: res.outputURL)
        XCTAssertFalse(afterAudit.hasGPS, "GPS deve ficar completamente removido")
        XCTAssertEqual(afterAudit.exifTagCount, 0, "EXIF deve ficar completamente removido")
        XCTAssertEqual(afterAudit.iptcTagCount, 0, "IPTC deve ficar completamente removido")
        XCTAssertEqual(res.width, 160)
        XCTAssertEqual(res.height, 120)

        let outModDate = try FileManager.default.attributesOfItem(atPath: res.outputURL.path)[.modificationDate] as? Date
        XCTAssertEqual(Int(outModDate?.timeIntervalSince1970 ?? 0), Int(pastDate.timeIntervalSince1970))
    }

    func testConvertsToPNGAndModernFormat() throws {
        let dirtyURL = try makeJPEGWithSensitiveMetadata()
        let outDir = FileManager.default.temporaryDirectory.appendingPathComponent("cleanray-fmt-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: dirtyURL)
            try? FileManager.default.removeItem(at: outDir)
        }

        let pngRes = try CleanEngine.clean(url: dirtyURL, options: CleanOptions(format: .png), outputDirectory: outDir)
        XCTAssertEqual(pngRes.outputURL.pathExtension, "png")
        XCTAssertFalse(CleanEngine.auditMetadata(at: pngRes.outputURL).hasGPS)

        let webRes = try CleanEngine.clean(url: dirtyURL, options: CleanOptions(format: .avif), outputDirectory: outDir)
        XCTAssertTrue(["avif", "heic", "jpg"].contains(webRes.outputURL.pathExtension))
        XCTAssertFalse(CleanEngine.auditMetadata(at: webRes.outputURL).hasGPS)
    }
}
