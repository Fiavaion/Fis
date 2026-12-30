#if canImport(RealityKit) && os(iOS)
import ARKit
import AVFoundation
import FisCore
import ImageIO
import RealityKit
import UIKit
import UniformTypeIdentifiers
import os

/// GLB/glTF loading is injected by the app target, which links GLTFKit2
/// (the one third-party dependency the PRD allows). Keeping it out of this
/// package keeps FisAR dependency-free and testable without it.
@MainActor
public enum GLTFLoading {
    public static var loader: ((URL) async throws -> Entity)?
    /// Writes an animated GLB/glTF as USDZ, keeping the animation at the given
    /// index. The GLB loader above shows such models but can't animate them;
    /// RealityKit plays the USDZ natively.
    public static var converter: ((_ source: URL, _ clipIndex: Int, _ output: URL) async throws -> Void)?

    public struct Unavailable: LocalizedError {
        public var errorDescription: String? {
            "This build can't open GLB files. Convert the model to USDZ on a Mac (Reality Converter or the AROR pipeline)."
        }
    }

    static func load(_ url: URL) async throws -> Entity {
        guard let loader else { throw Unavailable() }
        return try await loader(url)
    }
}

/// Saves and loads scans of spaces inside a bundle (PRD L1, L8).
public enum WorldMapStore {
    public static func data(for scan: SavedScan) throws -> Data {
        switch scan.content {
        case .worldMap(let map):
            return try NSKeyedArchiver.archivedData(withRootObject: map, requiringSecureCoding: true)
        #if FIS_FILM && targetEnvironment(simulator)
        case .film(let anchors):
            return try FilmScanFile(anchors: anchors).data()
        #endif
        }
    }

    /// The scan at a bundle path, or nil if there is none or it can't be read.
    public static func load(_ relativePath: String, in bundle: ExperienceBundle) -> SavedScan? {
        guard bundle.fileExists(relativePath) else { return nil }
        do {
            let data = try Data(contentsOf: bundle.url(for: relativePath))
            #if FIS_FILM && targetEnvironment(simulator)
            if let film = FilmScanFile(data) { return SavedScan(content: .film(film.transforms)) }
            #endif
            guard let map = try NSKeyedUnarchiver.unarchivedObject(ofClass: ARWorldMap.self, from: data) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            Log.anchors.notice("Loaded world map \(relativePath, privacy: .public): \(map.anchors.count) anchors, \(data.count) bytes")
            return SavedScan(content: .worldMap(map))
        } catch {
            Log.anchors.error("World map \(relativePath, privacy: .public) couldn't be loaded: \((error as NSError).domain, privacy: .public) \((error as NSError).code) \(error, privacy: .private)")
            return nil
        }
    }

    public static func status(_ s: ARFrame.WorldMappingStatus) -> String {
        switch s {
        case .mapped: "mapped"
        case .extending: "extending"
        case .limited: "limited"
        default: "notAvailable"
        }
    }
}

/// Prepares imported files: strips location metadata (PRD C5), downscales
/// large images (A14), and measures assets for the warning list (A2).
public enum ImportPipeline {
    public struct Result {
        public var path: String
        public var kind: ElementKind
        public var metrics: AssetMetrics
        public var warnings: [ImportWarning]
        /// For an animated GLB that was converted to USDZ: the animations the
        /// file offered and the one that was kept.
        public var sourceClips: [String] = []
        public var keptClip: Int?
        /// A private copy of the original, kept until the import is placed or
        /// discarded, so the author can choose a different animation.
        var stagedSource: URL?

        public var canChooseClip: Bool { stagedSource != nil && sourceClips.count > 1 }
    }

    public enum Failure: LocalizedError {
        case unsupported(String)
        public var errorDescription: String? {
            switch self {
            case .unsupported(let ext):
                UTType(filenameExtension: ext)?.conforms(to: .threeDContent) == true
                    ? String(localized: "\(ext.uppercased()) files can't be imported. Convert to USDZ on a Mac (Reality Converter or the AROR pipeline).")
                    : String(localized: "Files of type .\(ext) can't be imported.")
            }
        }
    }

    /// Copies `source` into the bundle and returns what the author should see
    /// before accepting it. Blocking warnings mean the file was not kept.
    @MainActor
    public static func importAsset(_ source: URL, into bundle: ExperienceBundle) async throws -> Result {
        let ext = source.pathExtension.lowercased()
        Log.importing.notice("Import \(source.lastPathComponent, privacy: .private) (.\(ext, privacy: .public))")
        guard let format = AssetPolicy.format(forExtension: ext) else {
            Log.importing.error("Import refused: unsupported .\(ext, privacy: .public)")
            throw Failure.unsupported(ext)
        }

        var working = source
        var cleanup: URL?
        switch format.kind {
        case .image:
            working = try sanitisedImage(source)
            cleanup = working
        case .video:
            working = try await sanitisedVideo(source)
            cleanup = working
        default:
            break
        }
        defer { if let cleanup { try? FileManager.default.removeItem(at: cleanup) } }

        var bytes = (try? working.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        var metrics = AssetMetrics(bytes: bytes)
        var sourceClips: [String] = []
        var stagedSource: URL?
        switch format {
        case .glb:
            let dir = source.deletingLastPathComponent()
            metrics = (try? GLBInspector.inspect(glb: Data(contentsOf: source), resourceExists: {
                FileManager.default.fileExists(atPath: dir.appendingPathComponent($0).path)
            })) ?? metrics
            // An animated GLB becomes a USDZ, which RealityKit can animate (PRD A8).
            if !metrics.animationClips.isEmpty, let usdz = await convertedGLB(source, clipIndex: 0) {
                sourceClips = metrics.animationClips
                working = usdz
                cleanup = usdz.deletingLastPathComponent()
                bytes = (try? usdz.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? bytes
                metrics.convertedToUSDZ = true
                // Measure what will be shown: the raw vertices ignore node transforms,
                // such as a root scale that gives a centimetre model its real size.
                if let entity = try? await Entity(contentsOf: usdz) {
                    let e = entity.visualBounds(relativeTo: nil).extents
                    metrics.boundingSize = Vec3(Double(e.x), Double(e.y), Double(e.z))
                }
                if sourceClips.count > 1 { stagedSource = try? stage(source) }
            }
        case .usdz, .reality:
            if let entity = try? await Entity(contentsOf: working) {
                metrics.triangles = triangleCount(entity)
                metrics.animationClips = entity.availableAnimations.compactMap(\.name)
                let e = entity.visualBounds(relativeTo: nil).extents
                metrics.boundingSize = Vec3(Double(e.x), Double(e.y), Double(e.z))
            }
        case .png, .jpg, .heic:
            metrics.maxTextureDimension = pixelSize(source).map { max($0.width, $0.height) }
        default:
            break
        }
        metrics.bytes = bytes
        let warnings = metrics.warnings(format: format)
        Log.importing.info("Measured \(format.rawValue, privacy: .public): \(bytes) bytes, \(metrics.triangles ?? -1) triangles, \(metrics.animationClips.count) clips")
        for w in warnings {
            Log.importing.notice("Import warning (severity \(w.severity.rawValue)): \(w.message, privacy: .private)")
        }
        if warnings.contains(where: { $0.severity == .blocking }) {
            Log.importing.error("Import blocked by a warning; file not kept")
            if let stagedSource { try? FileManager.default.removeItem(at: stagedSource.deletingLastPathComponent()) }
            return Result(path: "", kind: format.kind, metrics: metrics, warnings: warnings)
        }
        let path: String
        do {
            path = try bundle.importFile(working, preferredName: source.deletingPathExtension().lastPathComponent)
        } catch {
            if let stagedSource { try? FileManager.default.removeItem(at: stagedSource.deletingLastPathComponent()) }
            throw error
        }
        Log.importing.notice("Imported as \(path, privacy: .private)")
        return Result(path: path, kind: format.kind, metrics: metrics, warnings: warnings,
                      sourceClips: sourceClips, keptClip: sourceClips.isEmpty ? nil : 0, stagedSource: stagedSource)
    }

    /// Converts an animated GLB to USDZ in a temporary folder of its own.
    /// Nil if this build has no converter, or the result has no animation
    /// RealityKit can play; the GLB is then imported as it is.
    @MainActor
    static func convertedGLB(_ source: URL, clipIndex: Int) async -> URL? {
        guard let converter = GLTFLoading.converter else { return nil }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Converted-\(UUID().uuidString)", isDirectory: true)
        let out = dir.appendingPathComponent(source.deletingPathExtension().lastPathComponent).appendingPathExtension("usdz")
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try await converter(source, clipIndex, out)
            guard try await !Entity(contentsOf: out).availableAnimations.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
            Log.importing.notice("Converted animated GLB to USDZ, clip \(clipIndex)")
            return out
        } catch {
            Log.importing.error("GLB conversion failed, keeping the GLB: \((error as NSError).domain, privacy: .public) \((error as NSError).code) \(error, privacy: .private)")
            try? FileManager.default.removeItem(at: dir)
            return nil
        }
    }

    private static func stage(_ source: URL) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Staged-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let copy = dir.appendingPathComponent(source.lastPathComponent)
        try FileManager.default.copyItem(at: source, to: copy)
        return copy
    }

    /// Swaps the converted model in the bundle for one keeping a different
    /// animation of the same GLB. Returns the import unchanged if it can't.
    @MainActor
    public static func choosingClip(_ index: Int, for r: Result, in bundle: ExperienceBundle) async -> Result {
        guard r.canChooseClip, index != r.keptClip, r.sourceClips.indices.contains(index), let staged = r.stagedSource,
              let usdz = await convertedGLB(staged, clipIndex: index) else { return r }
        defer { try? FileManager.default.removeItem(at: usdz.deletingLastPathComponent()) }
        var next = r
        do {
            // Same path as before, so nothing else needs to know it changed.
            next.metrics.bytes = (try? usdz.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? r.metrics.bytes
            _ = try FileManager.default.replaceItemAt(try bundle.url(for: r.path), withItemAt: usdz)
            next.keptClip = index
            return next
        } catch {
            return r
        }
    }

    /// Ends an import: removes the staged original and, if the author
    /// discarded it, the file that was copied into the bundle.
    public static func finish(_ r: Result, keepingAsset: Bool, in bundle: ExperienceBundle) {
        if let staged = r.stagedSource { try? FileManager.default.removeItem(at: staged.deletingLastPathComponent()) }
        if !keepingAsset, !r.path.isEmpty, let u = try? bundle.url(for: r.path) { try? FileManager.default.removeItem(at: u) }
    }

    static func triangleCount(_ entity: Entity) -> Int {
        var total = 0
        func visit(_ e: Entity) {
            if let model = e.components[ModelComponent.self] {
                for m in model.mesh.contents.models {
                    for part in m.parts { total += (part.triangleIndices?.count ?? 0) / 3 }
                }
            }
            e.children.forEach(visit)
        }
        visit(entity)
        return total
    }

    static func pixelSize(_ url: URL) -> (width: Int, height: Int)? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return (w, h)
    }

    /// Re-encodes an image without GPS metadata, capped at 2048 px.
    static func sanitisedImage(_ url: URL) throws -> URL {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), let type = CGImageSourceGetType(src) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(url.pathExtension)
        guard let dest = CGImageDestinationCreateWithURL(out as CFURL, type, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let size = pixelSize(url)
        if let size, max(size.width, size.height) > AssetPolicy.maxTextureDimension {
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: AssetPolicy.maxTextureDimension,
            ]
            guard let thumb = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            CGImageDestinationAddImage(dest, thumb, nil)  // no metadata at all
        } else {
            let strip: [CFString: Any] = [kCGImagePropertyGPSDictionary: kCFNull as Any]
            CGImageDestinationAddImageFromSource(dest, src, 0, strip as CFDictionary)
        }
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
        return out
    }

    /// Image files in the bundle with a side longer than `maxDimension`
    /// pixels: the candidates for "make images smaller" at export (PRD S2).
    public static func oversizedImages(in bundle: ExperienceBundle, maxDimension: Int) -> [String] {
        let images = Set(bundle.experience.allReferencedFiles.filter {
            AssetPolicy.format(forExtension: ($0 as NSString).pathExtension)?.kind == .image && $0.hasPrefix(BundleLayout.assets + "/")
        })
        return images.sorted().filter { path in
            guard let url = try? bundle.url(for: path), let size = pixelSize(url) else { return false }
            return max(size.width, size.height) > maxDimension
        }
    }

    /// Re-encodes those images in place at `maxDimension` pixels, keeping
    /// each file's name and format. Returns the bytes saved. A file is only
    /// replaced once its smaller copy has been written in full.
    @discardableResult
    public static func shrinkImages(in bundle: ExperienceBundle, maxDimension: Int) throws -> Int {
        var saved = 0
        for path in oversizedImages(in: bundle, maxDimension: maxDimension) {
            let url = try bundle.url(for: path)
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), let type = CGImageSourceGetType(src) else { continue }
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxDimension,
            ]
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(url.pathExtension)
            guard let small = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary),
                  let dest = CGImageDestinationCreateWithURL(tmp as CFURL, type, 1, nil) else { continue }
            CGImageDestinationAddImage(dest, small, nil)
            guard CGImageDestinationFinalize(dest) else { continue }
            let before = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            let after = (try? tmp.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            guard after > 0, after < before else { try? FileManager.default.removeItem(at: tmp); continue }
            _ = try FileManager.default.replaceItemAt(url, withItemAt: tmp)
            saved += before - after
        }
        Log.importing.notice("Shrank images to \(maxDimension) px, saved \(saved) bytes")
        return saved
    }

    /// Re-wraps a video without location or other identifying metadata.
    static func sanitisedVideo(_ url: URL) async throws -> URL {
        let asset = AVURLAsset(url: url)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let isMov = url.pathExtension.lowercased() == "mov"
        let out = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(isMov ? "mov" : "mp4")
        session.metadata = []
        session.metadataItemFilter = .forSharing()
        try await session.export(to: out, as: isMov ? .mov : .mp4)
        return out
    }
}
#endif
