import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum CleanFormat: String, CaseIterable, Identifiable, Sendable {
    case jpeg
    case png
    case avif

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .jpeg: return "JPG"
        case .png: return "PNG"
        case .avif: return "AVIF"
        }
    }

    public var subtitle: String {
        switch self {
        case .jpeg: return "92% · Limpo"
        case .png: return "Sem perda"
        case .avif: return "Web leve"
        }
    }

    public var sonicPitchMultiplier: Double {
        switch self {
        case .jpeg: return 1.10
        case .png: return 0.98
        case .avif: return 0.88
        }
    }

    public static var supportsAVIFEncoding: Bool {
        guard let types = CGImageDestinationCopyTypeIdentifiers() as? [String] else { return false }
        return types.contains("public.avif")
    }

    public var resolvedUTType: CFString {
        switch self {
        case .jpeg: return UTType.jpeg.identifier as CFString
        case .png: return UTType.png.identifier as CFString
        case .avif:
            return Self.supportsAVIFEncoding ? ("public.avif" as CFString) : (UTType.heic.identifier as CFString)
        }
    }

    public var resolvedExtension: String {
        switch self {
        case .jpeg: return "jpg"
        case .png: return "png"
        case .avif: return Self.supportsAVIFEncoding ? "avif" : "heic"
        }
    }
}

public struct CleanOptions: Equatable, Sendable {
    public var format: CleanFormat
    public var stripMetadata: Bool
    public var preserveTimestamps: Bool

    public init(format: CleanFormat = .jpeg, stripMetadata: Bool = true, preserveTimestamps: Bool = true) {
        self.format = format
        self.stripMetadata = stripMetadata
        self.preserveTimestamps = preserveTimestamps
    }
}

public struct MetadataAudit: Equatable, Sendable {
    public let hasGPS: Bool
    public let exifTagCount: Int
    public let tiffTagCount: Int
    public let iptcTagCount: Int
    public let hasMakerNotes: Bool

    public var totalSensitiveTags: Int {
        (hasGPS ? 1 : 0) + exifTagCount + tiffTagCount + iptcTagCount + (hasMakerNotes ? 1 : 0)
    }

    public var summaryLabel: String {
        if hasGPS && exifTagCount > 0 { return "GPS + \(exifTagCount) EXIF removidos" }
        if hasGPS { return "GPS removido" }
        if totalSensitiveTags > 0 { return "\(totalSensitiveTags) metadados limpos" }
        return "Metadados limpos"
    }
}

public struct CleanResult: Sendable {
    public let sourceURL: URL
    public let outputURL: URL
    public let width: Int
    public let height: Int
    public let sourceBytes: Int64
    public let outputBytes: Int64
    public let removedAudit: MetadataAudit
    public let format: CleanFormat
}

public enum CleanError: LocalizedError {
    case unreadableImage(URL)
    case renderFailed
    case writeFailed(URL)

    public var errorDescription: String? {
        switch self {
        case .unreadableImage(let u): return "Não foi possível ler: \(u.lastPathComponent)"
        case .renderFailed: return "Falha ao reconstruir os píxeis limpos."
        case .writeFailed(let u): return "Não foi possível gravar: \(u.lastPathComponent)"
        }
    }
}

public enum CleanEngine {
    /// Chaves estruturais geradas automaticamente pelo ImageIO (não são metadados privados).
    private static let benignExifKeys: Set<String> = [
        kCGImagePropertyExifColorSpace as String,
        kCGImagePropertyExifPixelXDimension as String,
        kCGImagePropertyExifPixelYDimension as String
    ]

    /// Audita metadados privados presentes num ficheiro de imagem (GPS, EXIF, TIFF, IPTC, MakerApple).
    public static func auditMetadata(at url: URL) -> MetadataAudit {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else {
            return MetadataAudit(hasGPS: false, exifTagCount: 0, tiffTagCount: 0, iptcTagCount: 0, hasMakerNotes: false)
        }
        let gps = props[kCGImagePropertyGPSDictionary] as? [AnyHashable: Any]
        let rawExif = props[kCGImagePropertyExifDictionary] as? [String: Any] ?? [:]
        let sensitiveExifCount = rawExif.keys.filter { !benignExifKeys.contains($0) }.count
        let tiff = props[kCGImagePropertyTIFFDictionary] as? [AnyHashable: Any]
        let iptc = props[kCGImagePropertyIPTCDictionary] as? [AnyHashable: Any]
        let maker = props[kCGImagePropertyMakerAppleDictionary] as? [AnyHashable: Any]
        return MetadataAudit(
            hasGPS: !(gps?.isEmpty ?? true),
            exifTagCount: sensitiveExifCount,
            tiffTagCount: tiff?.count ?? 0,
            iptcTagCount: iptc?.count ?? 0,
            hasMakerNotes: !(maker?.isEmpty ?? true)
        )
    }

    /// Carrega imagem já orientada (coze rotação EXIF nos píxeis).
    public static func loadOrientedImage(from url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
        let w = (props?[kCGImagePropertyPixelWidth] as? Int) ?? 0
        let h = (props?[kCGImagePropertyPixelHeight] as? Int) ?? 0
        let maxDim = max(w, h)
        if maxDim > 0 {
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxDim
            ]
            if let img = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) {
                return img
            }
        }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    public static func uniqueOutputURL(for sourceURL: URL, format: CleanFormat, in directory: URL? = nil) -> URL {
        let dir = directory ?? sourceURL.deletingLastPathComponent()
        let base = sourceURL.deletingPathExtension().lastPathComponent
        let ext = format.resolvedExtension
        let first = dir.appendingPathComponent("\(base)-clean.\(ext)")
        if !FileManager.default.fileExists(atPath: first.path) { return first }
        for n in 2...999 {
            let cand = dir.appendingPathComponent("\(base)-clean-\(n).\(ext)")
            if !FileManager.default.fileExists(atPath: cand.path) { return cand }
        }
        return dir.appendingPathComponent("\(base)-clean-\(Int(Date().timeIntervalSince1970)).\(ext)")
    }

    /// Reconstrói a imagem num buffer sRGB limpo e grava sem GPS/EXIF/TIFF/IPTC/XMP.
    public static func clean(
        url: URL,
        options: CleanOptions = CleanOptions(),
        outputDirectory: URL? = nil
    ) throws -> CleanResult {
        let audit = auditMetadata(at: url)
        let srcAttrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let sourceBytes = (srcAttrs?[.size] as? Int64) ?? 0

        guard let oriented = loadOrientedImage(from: url) else {
            throw CleanError.unreadableImage(url)
        }

        let w = oriented.width
        let h = oriented.height
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let keepAlpha = (options.format == .png)
        let alphaInfo: CGImageAlphaInfo = keepAlpha ? .premultipliedLast : .noneSkipLast

        guard let ctx = CGContext(
            data: nil, width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: cs, bitmapInfo: alphaInfo.rawValue
        ) else {
            throw CleanError.renderFailed
        }
        if !keepAlpha {
            ctx.setFillColor(CGColor(colorSpace: cs, components: [1, 1, 1, 1])!)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        }
        ctx.draw(oriented, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let cleanBitmap = ctx.makeImage() else {
            throw CleanError.renderFailed
        }

        let candidates: [(utType: CFString, ext: String, quality: Double?)] = {
            switch options.format {
            case .jpeg:
                return [(UTType.jpeg.identifier as CFString, "jpg", 0.92)]
            case .png:
                return [(UTType.png.identifier as CFString, "png", nil)]
            case .avif:
                var list: [(CFString, String, Double?)] = []
                if CleanFormat.supportsAVIFEncoding {
                    list.append(("public.avif" as CFString, "avif", 0.78))
                }
                list.append((UTType.heic.identifier as CFString, "heic", 0.80))
                list.append((UTType.jpeg.identifier as CFString, "jpg", 0.80))
                return list
            }
        }()

        var finalURL: URL?
        for cand in candidates {
            let dir = outputDirectory ?? url.deletingLastPathComponent()
            let base = url.deletingPathExtension().lastPathComponent
            var candURL = dir.appendingPathComponent("\(base)-clean.\(cand.ext)")
            if FileManager.default.fileExists(atPath: candURL.path) {
                for n in 2...999 {
                    let alt = dir.appendingPathComponent("\(base)-clean-\(n).\(cand.ext)")
                    if !FileManager.default.fileExists(atPath: alt.path) { candURL = alt; break }
                }
            }
            guard let dest = CGImageDestinationCreateWithURL(candURL as CFURL, cand.utType, 1, nil) else { continue }
            var props: [CFString: Any] = [:]
            if let q = cand.quality { props[kCGImageDestinationLossyCompressionQuality] = q }
            if options.stripMetadata && cand.ext == "jpg" {
                props[kCGImagePropertyGPSDictionary] = kCFNull
                props[kCGImagePropertyExifDictionary] = kCFNull
                props[kCGImagePropertyTIFFDictionary] = kCFNull
                props[kCGImagePropertyIPTCDictionary] = kCFNull
                props[kCGImagePropertyMakerAppleDictionary] = kCFNull
            } else if !options.stripMetadata,
                      let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let origProps = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
                for key in [kCGImagePropertyExifDictionary, kCGImagePropertyTIFFDictionary, kCGImagePropertyIPTCDictionary] {
                    if let val = origProps[key] { props[key] = val }
                }
            }
            CGImageDestinationAddImage(dest, cleanBitmap, props.isEmpty ? nil : (props as CFDictionary))
            if CGImageDestinationFinalize(dest) {
                finalURL = candURL
                break
            } else {
                try? FileManager.default.removeItem(at: candURL)
            }
        }

        guard let outURL = finalURL else {
            throw CleanError.writeFailed(uniqueOutputURL(for: url, format: options.format, in: outputDirectory))
        }

        if options.preserveTimestamps, let srcAttrs {
            var dateAttrs: [FileAttributeKey: Any] = [:]
            if let creation = srcAttrs[.creationDate] { dateAttrs[.creationDate] = creation }
            if let mod = srcAttrs[.modificationDate] { dateAttrs[.modificationDate] = mod }
            if !dateAttrs.isEmpty {
                try? FileManager.default.setAttributes(dateAttrs, ofItemAtPath: outURL.path)
            }
        }

        let outBytes = (try? FileManager.default.attributesOfItem(atPath: outURL.path)[.size] as? Int64) ?? 0
        return CleanResult(
            sourceURL: url,
            outputURL: outURL,
            width: w,
            height: h,
            sourceBytes: sourceBytes,
            outputBytes: outBytes,
            removedAudit: audit,
            format: options.format
        )
    }
}
