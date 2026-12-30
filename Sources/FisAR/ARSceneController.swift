#if canImport(ARKit) && canImport(RealityKit) && os(iOS)
import ARKit
import Combine
import FisCore
import Observation
import RealityKit
import UIKit
import os

/// Owns the ARView and its ARSession for both modes. All ARKit and
/// RealityKit calls live in this module so API changes between iOS
/// releases stay local (PRD risk: RealityKit API churn).
///
/// `ARView` is used rather than `RealityView` because author and player
/// modes need the `ARSession` directly: world map capture, initial world
/// maps, geotracking and detection images (PRD L1–L4, P5).
@MainActor
@Observable
public final class ARSceneController: NSObject {
    public enum Mode: Equatable { case idle, authoring, world, geo }

    public let arView: ARView
    public private(set) var mode: Mode = .idle
    public private(set) var isTrackingNormal = false
    public private(set) var trackingHint: String?
    public private(set) var isRelocalising = false
    public private(set) var mappingStatus: ARFrame.WorldMappingStatus = .notAvailable
    public private(set) var geoLocalised = false
    public private(set) var hasDetectedPlane = false
    public let hasLiDAR = ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh)

    /// A marker, geo anchor or element anchor restored from a scan appeared or changed.
    @ObservationIgnored public var onAnchor: ((SessionAnchor) -> Void)?
    /// The session finished relocalising against the world map it was given.
    @ObservationIgnored public var onRelocalised: (() -> Void)?
    /// Called once per rendered frame with seconds since the last frame.
    @ObservationIgnored public var onUpdate: ((TimeInterval) -> Void)?

    /// Prefix for ARAnchors this app adds to world maps; the rest is the manifest anchor id.
    nonisolated public static let anchorPrefix = "fis:"
    /// Scans saved before the app was renamed from Cuardach use this prefix.
    nonisolated static let legacyAnchorPrefix = "cuardach:"

    /// The manifest anchor id an ARAnchor's name stands for, if this app made it.
    nonisolated public static func anchorId(fromName name: String?) -> String? {
        guard let name else { return nil }
        for p in [anchorPrefix, legacyAnchorPrefix] where name.hasPrefix(p) { return String(name.dropFirst(p.count)) }
        return nil
    }

    @ObservationIgnored private var placed: [String: AnchorEntity] = [:]
    @ObservationIgnored private var updateSubscription: Cancellable?
    @ObservationIgnored private var expectingRelocalisation = false
    /// Last logged states, so the per-frame and per-update callbacks log changes only.
    @ObservationIgnored private var geoState: ARGeoTrackingStatus.State?
    @ObservationIgnored private var markerTracked: [UUID: Bool] = [:]
    #if FIS_FILM && targetEnvironment(simulator)
    /// The virtual room that stands in for the camera in film mode (ADR-004).
    @ObservationIgnored let film: FilmStage?
    #endif

    public override init() {
        // NSObject's init is nonisolated; this class is only ever made on the main actor.
        #if FIS_FILM && targetEnvironment(simulator)
        let film = MainActor.assumeIsolated { FilmStage.fromLaunch() }
        self.film = film
        arView = MainActor.assumeIsolated { ARView(frame: .zero, cameraMode: film == nil ? .ar : .nonAR, automaticallyConfigureSession: false) }
        #else
        arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        #endif
        super.init()
        MainActor.assumeIsolated {
            EntityFactory.registerComponents()
            arView.session.delegate = self
            arView.renderOptions.insert(.disableMotionBlur)
            updateSubscription = arView.scene.subscribe(to: SceneEvents.Update.self) { [weak self] event in
                self?.onUpdate?(event.deltaTime)
            }
            #if FIS_FILM && targetEnvironment(simulator)
            film?.install(in: arView) { [weak self] event in self?.apply(event) }
            #endif
        }
    }

    // MARK: Sessions

    private func worldConfiguration() -> ARWorldTrackingConfiguration {
        let c = ARWorldTrackingConfiguration()
        c.planeDetection = [.horizontal, .vertical]
        c.environmentTexturing = .automatic
        if hasLiDAR {
            c.sceneReconstruction = .mesh
            arView.environment.sceneUnderstanding.options.insert(.occlusion)
        }
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            c.frameSemantics.insert(.personSegmentationWithDepth)
        }
        return c
    }

    /// Author mode: world tracking so a world map can be captured (PRD L1).
    public func runAuthoring(initialMap: SavedScan? = nil, markers: [MarkerImage] = []) {
        run(worldConfiguration(), mode: .authoring, scan: initialMap, markers: markers)
    }

    /// Player mode with a saved scan and/or markers.
    public func runWorld(map: SavedScan?, markers: [MarkerImage]) {
        run(worldConfiguration(), mode: .world, scan: map, markers: markers)
    }

    /// Player mode with Apple Location Anchors (PRD P5 tier 1).
    public func runGeo(markers: [MarkerImage]) {
        let c = ARGeoTrackingConfiguration()
        c.planeDetection = [.horizontal, .vertical]
        c.environmentTexturing = .automatic
        run(c, mode: .geo, scan: nil, markers: markers)
    }

    private func run(_ c: ARConfiguration, mode: Mode, scan: SavedScan?, markers: [MarkerImage]) {
        let images = Set(markers.map(\.referenceImage))
        if let c = c as? ARWorldTrackingConfiguration {
            if case .worldMap(let map)? = scan?.content { c.initialWorldMap = map }
            c.detectionImages = images
            c.maximumNumberOfTrackedImages = min(4, images.count)
        } else if let c = c as? ARGeoTrackingConfiguration {
            c.detectionImages = images
            c.maximumNumberOfTrackedImages = min(4, images.count)
        }
        let relocalising = scan != nil
        removeAllElements()
        expectingRelocalisation = relocalising
        isRelocalising = relocalising
        geoLocalised = false
        hasDetectedPlane = false
        self.mode = mode
        geoState = nil
        markerTracked.removeAll()
        Log.session.notice("Run \(String(describing: mode), privacy: .public) session: relocalising \(relocalising), \(markers.count) markers, LiDAR \(self.hasLiDAR)")
        #if FIS_FILM && targetEnvironment(simulator)
        if let film {
            isTrackingNormal = false
            trackingHint = String(localized: "Starting up… move the device gently.")
            mappingStatus = .notAvailable
            film.start(markers: markers, scan: scan)
            return
        }
        #endif
        arView.session.run(c, options: [.resetTracking, .removeExistingAnchors])
    }

    /// Adds or changes marker images without resetting tracking, so placed
    /// content stays where it is.
    public func updateDetectionImages(_ markers: [MarkerImage]) {
        #if FIS_FILM && targetEnvironment(simulator)
        if let film { film.setMarkers(markers); return }
        #endif
        let images = Set(markers.map(\.referenceImage))
        guard let current = arView.session.configuration else { return }
        Log.session.info("Detection images now \(images.count)")
        if let c = current as? ARWorldTrackingConfiguration {
            c.detectionImages = images
            c.maximumNumberOfTrackedImages = min(4, images.count)
            arView.session.run(c, options: [])
        } else if let c = current as? ARGeoTrackingConfiguration {
            c.detectionImages = images
            c.maximumNumberOfTrackedImages = min(4, images.count)
            arView.session.run(c, options: [])
        }
    }

    public func pause() {
        Log.session.info("Pause session")
        #if FIS_FILM && targetEnvironment(simulator)
        film?.stop()
        #endif
        arView.session.pause()
        mode = .idle
    }

    public static var geoTrackingSupported: Bool { ARGeoTrackingConfiguration.isSupported }

    public static func geoAvailable(at c: Coordinate) async -> Bool {
        guard ARGeoTrackingConfiguration.isSupported else { return false }
        // No async overload in the SDK; wrap the completion handler.
        return await withCheckedContinuation { cont in
            ARGeoTrackingConfiguration.checkAvailability(
                at: CLLocationCoordinate2D(latitude: c.lat, longitude: c.long)
            ) { available, _ in cont.resume(returning: available) }
        }
    }

    // MARK: Placement

    /// The world transform of the surface under a screen point (PRD A6).
    public func surfaceTransform(at point: CGPoint) -> simd_float4x4? {
        #if FIS_FILM && targetEnvironment(simulator)
        if let film { return film.surface(at: point, in: arView) }
        #endif
        return arView.raycast(from: point, allowing: .estimatedPlane, alignment: .any).first?.worldTransform
    }

    /// Height of the surface below a world point, for "Drop onto surface": a
    /// detected plane, else the nearest scene geometry that isn't an element.
    public func surfaceHeight(below p: SIMD3<Float>) -> Float? {
        #if FIS_FILM && targetEnvironment(simulator)
        if let film { return film.surfaceHeight(below: p) }
        #endif
        let below = arView.session.raycast(ARRaycastQuery(origin: p + [0, 0.5, 0], direction: [0, -1, 0],
                                                          allowing: .estimatedPlane, alignment: .horizontal))
        if let y = below.first?.worldTransform.columns.3.y { return y }
        return arView.scene.raycast(origin: p + [0, 0.5, 0], direction: [0, -1, 0], length: 5, query: .nearest)
            .first { $0.entity.components[ElementTag.self] == nil }?.position.y
    }

    /// The surface under the centre of the screen: where new elements land.
    public func surfaceAtCentre() -> simd_float4x4? {
        surfaceTransform(at: CGPoint(x: arView.bounds.midX, y: arView.bounds.midY))
    }

    public var cameraTransform: simd_float4x4? {
        #if FIS_FILM && targetEnvironment(simulator)
        if let film { return film.cameraTransform }
        #endif
        return arView.session.currentFrame?.camera.transform
    }

    /// Places an element's container under a world-space anchor.
    public func place(_ container: ModelEntity, elementId: String, world: simd_float4x4, local: FisCore.Transform) {
        remove(elementId: elementId)
        let anchor = AnchorEntity(world: world)
        container.transform = RealityKit.Transform(local)
        anchor.addChild(container)
        arView.scene.addAnchor(anchor)
        placed[elementId] = anchor
    }

    /// Places an element relative to a session anchor (marker, geo, or one
    /// restored from a scan), applying the manifest's local transform.
    public func place(_ container: ModelEntity, elementId: String, on sessionAnchor: SessionAnchor, local: FisCore.Transform) {
        remove(elementId: elementId)
        let anchor = sessionAnchor.arAnchor.map { AnchorEntity(anchor: $0) } ?? AnchorEntity(world: sessionAnchor.transform)
        container.transform = RealityKit.Transform(local)
        anchor.addChild(container)
        arView.scene.addAnchor(anchor)
        placed[elementId] = anchor
    }

    public func remove(elementId: String) {
        if let a = placed.removeValue(forKey: elementId) { arView.scene.removeAnchor(a) }
    }

    public func removeAllElements() {
        for a in placed.values { arView.scene.removeAnchor(a) }
        placed.removeAll()
    }

    public func isPlaced(_ elementId: String) -> Bool { placed[elementId] != nil }

    /// World transform of the anchor an element hangs from.
    public func anchorWorld(of elementId: String) -> simd_float4x4? {
        placed[elementId]?.transformMatrix(relativeTo: nil)
    }

    /// The element's container's world transform, for saving.
    public func worldTransform(of elementId: String) -> simd_float4x4? {
        placed[elementId]?.children.first?.transformMatrix(relativeTo: nil)
    }

    /// Element under a screen point, walking up from the hit entity to its tagged container.
    public func elementId(at point: CGPoint) -> String? {
        var e = arView.entity(at: point)
        while let cur = e {
            if let tag = cur.components[ElementTag.self] { return tag.elementId }
            e = cur.parent
        }
        return nil
    }

    // MARK: World maps

    /// Adds named anchors at the given world transforms and captures the
    /// scan containing them (PRD L1). The anchors travel in the scan; on
    /// relocalisation they are restored by name.
    public func captureScan(anchors: [(id: String, world: simd_float4x4)]) async throws -> SavedScan {
        #if FIS_FILM && targetEnvironment(simulator)
        if film != nil {
            return SavedScan(content: .film(Dictionary(anchors.map { (Self.anchorPrefix + $0.id, $0.world) }) { a, _ in a }))
        }
        #endif
        let session = arView.session
        for existing in session.currentFrame?.anchors ?? [] where Self.anchorId(fromName: existing.name) != nil {
            session.remove(anchor: existing)
        }
        for a in anchors {
            session.add(anchor: ARAnchor(name: Self.anchorPrefix + a.id, transform: a.world))
        }
        do {
            let map = try await session.currentWorldMap()
            Log.anchors.notice("Captured world map: \(anchors.count) element anchors, \(map.anchors.count) anchors in all")
            return SavedScan(content: .worldMap(map))
        } catch {
            Log.anchors.error("World map capture failed: \(error, privacy: .public)")
            throw error
        }
    }

    // MARK: Geo

    /// Converts a world position to latitude/longitude/altitude. Requires a
    /// localised geotracking session.
    public func geoLocation(of world: SIMD3<Float>) async throws -> (Coordinate, Double) {
        let (c, alt) = try await arView.session.geoLocation(forPoint: world)
        return (Coordinate(lat: c.latitude, long: c.longitude), alt)
    }

    /// Adds an ARGeoAnchor named after the manifest anchor id.
    public func addGeoAnchor(id: String, coordinate: Coordinate, altitude: Double?) {
        let c = CLLocationCoordinate2D(latitude: coordinate.lat, longitude: coordinate.long)
        let a = altitude.map { ARGeoAnchor(name: Self.anchorPrefix + id, coordinate: c, altitude: $0) }
            ?? ARGeoAnchor(name: Self.anchorPrefix + id, coordinate: c)
        arView.session.add(anchor: a)
    }

    // MARK: Observations (PRD P7)

    /// Distance and in-view state for each placed element.
    public func observations() -> [ElementObservation] {
        guard let cam = cameraTransform else { return [] }
        let camPos = SIMD3<Float>(cam.columns.3.x, cam.columns.3.y, cam.columns.3.z)
        let bounds = arView.bounds
        let central = bounds.insetBy(dx: bounds.width * 0.2, dy: bounds.height * 0.2)
        return placed.compactMap { id, anchor in
            guard let container = anchor.children.first, container.isEnabled else { return nil }
            let p = container.position(relativeTo: nil)
            let d = Double(simd_distance(p, camPos))
            var inView = false
            if let screen = arView.project(p) {
                // Behind the camera, project() can still return a point; check direction too.
                let forward = -SIMD3<Float>(cam.columns.2.x, cam.columns.2.y, cam.columns.2.z)
                inView = central.contains(screen) && simd_dot(simd_normalize(p - camPos), forward) > 0
            }
            return ElementObservation(elementId: id, distanceM: d, inView: inView)
        }
    }
}

extension ARSceneController {
    private func trackingBecameNormal() {
        isTrackingNormal = true
        trackingHint = nil
        if expectingRelocalisation {
            expectingRelocalisation = false
            isRelocalising = false
            Log.session.notice("Relocalised against the world map")
            onRelocalised?()
        }
    }

    #if FIS_FILM && targetEnvironment(simulator)
    /// Film mode's stand-ins for ARKit's delegate calls (ADR-004).
    private func apply(_ event: FilmStage.Event) {
        switch event {
        case .trackingNormal:
            hasDetectedPlane = true
            trackingBecameNormal()
        case .mapping(let status):
            mappingStatus = status
        case .anchor(let a):
            onAnchor?(a)
        }
    }
    #endif
}

extension ARSceneController: ARSessionDelegate {
    nonisolated public func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
        MainActor.assumeIsolated {
            for a in anchors {
                if a is ARPlaneAnchor, !hasDetectedPlane {
                    hasDetectedPlane = true
                    Log.anchors.info("First plane detected")
                }
                if let image = a as? ARImageAnchor {
                    Log.anchors.notice("Marker detected: \(image.referenceImage.name ?? "?", privacy: .public)")
                } else if a is ARGeoAnchor {
                    Log.anchors.info("Geo anchor added: \(a.name ?? "?", privacy: .public)")
                } else if let name = a.name, Self.anchorId(fromName: name) != nil {
                    Log.anchors.info("Anchor restored from world map: \(name, privacy: .public)")
                }
                if let s = SessionAnchor(a) { onAnchor?(s) }
            }
        }
    }

    nonisolated public func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
        MainActor.assumeIsolated {
            // Image anchors report tracking on update; geo anchors become usable once tracked.
            for a in anchors where a is ARImageAnchor || a is ARGeoAnchor {
                if let image = a as? ARImageAnchor, markerTracked.updateValue(image.isTracked, forKey: image.identifier) != image.isTracked {
                    Log.anchors.info("Marker \(image.referenceImage.name ?? "?", privacy: .public) \(image.isTracked ? "tracked" : "lost", privacy: .public)")
                }
                if let s = SessionAnchor(a) { onAnchor?(s) }
            }
        }
    }

    nonisolated public func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
        let state = camera.trackingState
        MainActor.assumeIsolated {
            Log.session.info("Tracking \(String(describing: state), privacy: .public)")
            switch state {
            case .normal:
                trackingBecameNormal()
            case .limited(let reason):
                isTrackingNormal = false
                switch reason {
                case .relocalizing: trackingHint = String(localized: "Matching this place… move slowly and look at what you scanned.")
                case .excessiveMotion: trackingHint = String(localized: "Move a little more slowly.")
                case .insufficientFeatures: trackingHint = String(localized: "Point at something with more detail or light.")
                case .initializing: trackingHint = String(localized: "Starting up… move the device gently.")
                @unknown default: trackingHint = nil
                }
            case .notAvailable:
                isTrackingNormal = false
                trackingHint = String(localized: "AR isn't available right now.")
            }
        }
    }

    nonisolated public func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let status = frame.worldMappingStatus
        let geoStatus = frame.geoTrackingStatus
        let geo = geoStatus?.state
        MainActor.assumeIsolated {
            if mappingStatus != status {
                Log.session.info("World mapping \(WorldMapStore.status(status), privacy: .public)")
                mappingStatus = status
            }
            if geoState != geo, let geoStatus {
                geoState = geo
                Log.session.info("Geo tracking state \(geoStatus.state.rawValue), reason \(geoStatus.stateReason.rawValue), accuracy \(geoStatus.accuracy.rawValue)")
            }
            let localised = geo == .localized
            if geoLocalised != localised { geoLocalised = localised }
        }
    }

    nonisolated public func session(_ session: ARSession, didFailWithError error: Error) {
        let message = (error as? ARError)?.localizedDescription ?? error.localizedDescription
        Log.session.error("Session failed: \(error, privacy: .public)")
        MainActor.assumeIsolated { trackingHint = message }
    }

    nonisolated public func sessionWasInterrupted(_ session: ARSession) {
        Log.session.notice("Session interrupted")
    }

    nonisolated public func sessionInterruptionEnded(_ session: ARSession) {
        Log.session.notice("Session interruption ended")
    }
}

extension RealityKit.Transform {
    /// Manifest transform → RealityKit.
    public init(_ t: FisCore.Transform) {
        self.init(scale: SIMD3<Float>(Float(t.scale.x), Float(t.scale.y), Float(t.scale.z)),
                  rotation: simd_quatf(ix: Float(t.rotation.x), iy: Float(t.rotation.y), iz: Float(t.rotation.z), r: Float(t.rotation.w)),
                  translation: SIMD3<Float>(Float(t.position.x), Float(t.position.y), Float(t.position.z)))
    }
}

extension FisCore.Transform {
    /// RealityKit → manifest transform.
    public init(_ t: RealityKit.Transform) {
        self.init(position: Vec3(Double(t.translation.x), Double(t.translation.y), Double(t.translation.z)),
                  rotation: Quat(Double(t.rotation.imag.x), Double(t.rotation.imag.y), Double(t.rotation.imag.z), Double(t.rotation.real)),
                  scale: Vec3(Double(t.scale.x), Double(t.scale.y), Double(t.scale.z)))
    }
}

extension Matrix4 {
    public init(_ m: simd_float4x4) {
        self.init([m.columns.0, m.columns.1, m.columns.2, m.columns.3].flatMap { [Double($0.x), Double($0.y), Double($0.z), Double($0.w)] })
    }

    public var simd: simd_float4x4? {
        guard isValid else { return nil }
        let v = values.map(Float.init)
        return simd_float4x4(SIMD4(v[0], v[1], v[2], v[3]), SIMD4(v[4], v[5], v[6], v[7]),
                             SIMD4(v[8], v[9], v[10], v[11]), SIMD4(v[12], v[13], v[14], v[15]))
    }
}
#endif
