import AppKit
import CleanRayCore
import Foundation
import UniformTypeIdentifiers

@Observable
@MainActor
final class CleanRayViewModel {
    var selectedFormat: CleanFormat = .jpeg {
        didSet {
            CLSoundEngine.shared.playClick(pitch: selectedFormat.sonicPitchMultiplier)
            DesktopCleanGun.shared.refreshHUD()
        }
    }
    var stripMetadata: Bool = true {
        didSet { CLSoundEngine.shared.playClick(pitch: stripMetadata ? 1.08 : 0.90) }
    }
    var preserveTimestamps: Bool = true {
        didSet { CLSoundEngine.shared.playClick(pitch: preserveTimestamps ? 1.04 : 0.94) }
    }
    var isMuted: Bool = false {
        didSet { CLSoundEngine.shared.isMuted = isMuted }
    }

    var sourceURL: URL?
    var sourcePreview: NSImage?
    var currentResult: CleanResult?
    var savedURL: URL?
    var isZapping: Bool = false
    var showChamberFlash: Bool = false
    var flashID = UUID()
    var statusBanner: String?
    var lifetimeCleaned: Int = UserDefaults.standard.integer(forKey: "cleanray.lifetime")

    private let sessionFolder: URL = {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("CleanRay-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    var options: CleanOptions {
        CleanOptions(format: selectedFormat, stripMetadata: stripMetadata, preserveTimestamps: preserveTimestamps)
    }

    var specLine: String {
        let priv = stripMetadata ? "GPS+EXIF OFF" : "EXIF mantido"
        let date = preserveTimestamps ? " · Data original" : ""
        return "\(selectedFormat.title) (\(selectedFormat.subtitle)) · \(priv)\(date)"
    }

    var canZap: Bool { sourceURL != nil && !isZapping }

    func selectFormat(_ format: CleanFormat) {
        selectedFormat = format
        if sourceURL != nil { zapCurrent() }
    }

    func toggleStripMetadata() {
        stripMetadata.toggle()
        if sourceURL != nil { zapCurrent() }
    }

    func togglePreserveTimestamps() {
        preserveTimestamps.toggle()
        if sourceURL != nil { zapCurrent() }
    }

    func loadSourceURL(_ url: URL, autoFire: Bool = true) {
        guard let ut = UTType(filenameExtension: url.pathExtension), ut.conforms(to: .image) else {
            statusBanner = "Ficheiro não é imagem"
            return
        }
        sourceURL = url
        sourcePreview = NSImage(contentsOf: url)
        currentResult = nil
        savedURL = nil
        statusBanner = nil
        if autoFire { zapCurrent() }
    }

    func zapCurrent() {
        guard let url = sourceURL, !isZapping else { return }
        isZapping = true
        let opts = options
        let outDir = sessionFolder

        CLSoundEngine.shared.playZap(pitch: opts.format.sonicPitchMultiplier)
        flashID = UUID()
        showChamberFlash = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.showChamberFlash = false }

        Task.detached(priority: .userInitiated) {
            do {
                let res = try CleanEngine.clean(url: url, options: opts, outputDirectory: outDir)
                let preview = NSImage(contentsOf: res.outputURL)
                await MainActor.run {
                    self.currentResult = res
                    self.savedURL = nil
                    if let preview { self.sourcePreview = preview }
                    self.lifetimeCleaned += 1
                    UserDefaults.standard.set(self.lifetimeCleaned, forKey: "cleanray.lifetime")
                    let kb = max(1, res.outputBytes / 1024)
                    self.statusBanner = "\(res.removedAudit.summaryLabel) · \(kb) KB"
                    self.isZapping = false
                }
            } catch {
                await MainActor.run {
                    self.statusBanner = error.localizedDescription
                    self.isZapping = false
                }
            }
        }
    }

    func zapDesktopURL(_ url: URL, completion: @escaping @MainActor (Result<CleanResult, Error>) -> Void) {
        let opts = options
        Task.detached(priority: .userInitiated) {
            do {
                let res = try CleanEngine.clean(url: url, options: opts)
                let out = NSImage(contentsOf: res.outputURL)
                await MainActor.run {
                    self.sourceURL = url
                    self.sourcePreview = out ?? NSImage(contentsOf: url)
                    self.currentResult = res
                    self.savedURL = res.outputURL
                    self.lifetimeCleaned += 1
                    UserDefaults.standard.set(self.lifetimeCleaned, forKey: "cleanray.lifetime")
                    let kb = max(1, res.outputBytes / 1024)
                    self.statusBanner = "\(res.removedAudit.summaryLabel) · \(kb) KB"
                    completion(.success(res))
                }
            } catch {
                await MainActor.run { completion(.failure(error)) }
            }
        }
    }

    func openFilePicker() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url { loadSourceURL(url, autoFire: true) }
    }

    func pasteFromClipboard() {
        let pb = NSPasteboard.general
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], let first = urls.first {
            loadSourceURL(first, autoFire: true); return
        }
        if let img = NSImage(pasteboard: pb), let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("cleanray-clip-\(Int(Date().timeIntervalSince1970)).png")
            if (try? png.write(to: tmp)) != nil { loadSourceURL(tmp, autoFire: true) }
        }
    }

    func copyCurrentToClipboard() {
        guard let url = currentResult?.outputURL, let img = NSImage(contentsOf: url) else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([img, url as NSURL])
        statusBanner = "Copiado para o Clipboard"
    }

    func saveCurrent() {
        if let savedURL {
            NSWorkspace.shared.activateFileViewerSelecting([savedURL])
            return
        }
        guard let res = currentResult else { return }
        if NSEvent.modifierFlags.contains(.option) {
            saveCurrentAs()
            return
        }
        let tmpPath = FileManager.default.temporaryDirectory.standardizedFileURL.path
        guard let src = sourceURL, !src.standardizedFileURL.path.hasPrefix(tmpPath) else {
            saveCurrentAs()
            return
        }
        let folder = src.deletingLastPathComponent()
        let base = res.outputURL.deletingPathExtension().lastPathComponent
        let ext = res.outputURL.pathExtension
        var dest = folder.appendingPathComponent("\(base).\(ext)")
        var n = 2
        while FileManager.default.fileExists(atPath: dest.path) {
            dest = folder.appendingPathComponent("\(base)-\(n).\(ext)")
            n += 1
        }
        if (try? FileManager.default.copyItem(at: res.outputURL, to: dest)) != nil {
            if preserveTimestamps, let srcAttrs = try? FileManager.default.attributesOfItem(atPath: src.path) {
                var dateAttrs: [FileAttributeKey: Any] = [:]
                if let c = srcAttrs[.creationDate] { dateAttrs[.creationDate] = c }
                if let m = srcAttrs[.modificationDate] { dateAttrs[.modificationDate] = m }
                if !dateAttrs.isEmpty { try? FileManager.default.setAttributes(dateAttrs, ofItemAtPath: dest.path) }
            }
            savedURL = dest
            CLSoundEngine.shared.playClick(pitch: 1.12)
            statusBanner = "Guardado: \(dest.lastPathComponent)"
        }
    }

    func saveCurrentAs() {
        guard let res = currentResult else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = res.outputURL.lastPathComponent
        if panel.runModal() == .OK, let dst = panel.url {
            try? FileManager.default.removeItem(at: dst)
            if (try? FileManager.default.copyItem(at: res.outputURL, to: dst)) != nil {
                savedURL = dst
                CLSoundEngine.shared.playClick(pitch: 1.12)
                statusBanner = "Guardado: \(dst.lastPathComponent)"
            }
        }
    }

    func clearChamber() {
        sourceURL = nil; sourcePreview = nil; currentResult = nil; savedURL = nil; statusBanner = nil
    }
}
