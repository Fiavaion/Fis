#if canImport(ARKit) && canImport(RealityKit) && os(iOS)
import ARKit
import FisCore
import UIKit

/// Something the session found, in Fís's terms: a printed marker, an Apple
/// Location Anchor, or an element's anchor restored from a saved scan. Author
/// and player modes see only this, so ARKit and film mode (ADR-004) feed the
/// same path.
public struct SessionAnchor {
    public enum Kind: Equatable, Sendable { case marker, geo, restored }

    public let kind: Kind
    /// The manifest anchor id: the marker's name, or the id in a `fis:` name.
    public let anchorId: String
    /// Markers and geo anchors come and go; restored anchors are always tracked.
    public let isTracked: Bool
    /// World transform. For a marker: centred on the image, y out of its face,
    /// the image's top towards -z (ARKit's convention for image anchors).
    public let transform: simd_float4x4
    /// The ARKit anchor on a device, so content follows it as ARKit refines it.
    let arAnchor: ARAnchor?

    /// Nil for anchors that are none of Fís's business, such as planes.
    init?(_ a: ARAnchor) {
        if let image = a as? ARImageAnchor {
            guard let name = image.referenceImage.name else { return nil }
            (kind, anchorId, isTracked) = (.marker, name, image.isTracked)
        } else if let geo = a as? ARGeoAnchor {
            guard let id = ARSceneController.anchorId(fromName: geo.name) else { return nil }
            (kind, anchorId, isTracked) = (.geo, id, geo.isTracked)
        } else if let id = ARSceneController.anchorId(fromName: a.name) {
            (kind, anchorId, isTracked) = (.restored, id, true)
        } else {
            return nil
        }
        transform = a.transform
        arAnchor = a
    }

    #if FIS_FILM && targetEnvironment(simulator)
    init(film kind: Kind, anchorId: String, isTracked: Bool, transform: simd_float4x4) {
        (self.kind, self.anchorId, self.isTracked, self.transform, arAnchor) = (kind, anchorId, isTracked, transform, nil)
    }
    #endif
}

/// A printed marker the session should look for. `physicalWidthM` is the
/// printed width of the whole image, quiet zone included.
public struct MarkerImage {
    public let name: String
    /// The image's path in the bundle: anchors that share one printed marker share it.
    public let file: String
    public let image: CGImage
    public let physicalWidthM: Double

    public init?(anchor: FisCore.Anchor, image: UIImage) {
        guard let file = anchor.imageFile, let cg = image.cgImage, let w = anchor.physicalWidthM, w > 0 else { return nil }
        (name, self.file, self.image, physicalWidthM) = (anchor.id, file, cg, w)
    }

    var referenceImage: ARReferenceImage {
        let ref = ARReferenceImage(image, orientation: .up, physicalWidth: CGFloat(physicalWidthM))
        ref.name = name
        return ref
    }
}

/// A saved scan of a space (PRD L1, L8): an ARWorldMap on a device.
public struct SavedScan {
    enum Content {
        case worldMap(ARWorldMap)
        #if FIS_FILM && targetEnvironment(simulator)
        /// Film mode's scan: the named anchors' transforms in the room (ADR-004).
        case film([String: simd_float4x4])
        #endif
    }

    let content: Content
}
#endif
