#if FIS_FILM && targetEnvironment(simulator) && canImport(ARKit) && canImport(RealityKit) && os(iOS)
import ARKit
import Combine
import Foundation
import ImageIO
import RealityKit
import UIKit

// Film mode (ADR-004): a virtual room in place of the camera, so the how-to
// series can film author and player modes in the Simulator. Compiled only into
// a Simulator build given `-DFIS_FILM`, and on only when the app is launched
// with `-FisFilmRoom <name>`. Nothing here is in any build this repo makes.

/// The room's layout: where the camera starts, named camera poses, and the
/// spots where printed markers lie. Read from `room.json`, or built in code
/// for the `test` room.
struct FilmRoom {
    struct Pose { var position: SIMD3<Float>; var lookAt: SIMD3<Float> }
    struct Spot { var name: String; var position: SIMD3<Float>; var normal: SIMD3<Float>; var up: SIMD3<Float> }

    var start: Pose
    var poses: [String: Pose]
    var spots: [Spot]
    var scanSeconds: Double
    /// The folder holding `room.usdz` and `environment.exr`; nil for the test room.
    var folder: URL?

    /// A floor, a table and two walls, in flat colours: for tests, needing no files.
    static func test() -> FilmRoom {
        FilmRoom(start: Pose(position: [0, 1.3, -0.25], lookAt: [0, 0.74, -1.0]),
                 poses: ["table": Pose(position: [0, 1.3, -0.25], lookAt: [0, 0.74, -1.0]),
                         "overview": Pose(position: [0.9, 1.6, 0.6], lookAt: [0, 0.9, -1.2])],
                 spots: [Spot(name: "table-left", position: [-0.5, 0.74, -1.1], normal: [0, 1, 0], up: [0, 0, -1]),
                         Spot(name: "table-right", position: [0.5, 0.74, -1.1], normal: [0, 1, 0], up: [0, 0, -1]),
                         Spot(name: "wall-back", position: [0.5, 1.35, -2.18], normal: [0, 0, 1], up: [0, 1, 0]),
                         Spot(name: "wall-left", position: [-1.98, 1.35, -1.0], normal: [1, 0, 0], up: [0, 1, 0])],
                 scanSeconds: 3)
    }

    /// `room.json` in a folder. Keys: `camera` {position, look_at}, `poses`
    /// {name: {position, look_at}}, `marker_spots` [{name, position, normal,
    /// up?}], `scan_seconds`. Metres, y up.
    static func load(folder: URL) throws -> FilmRoom {
        struct P: Decodable { var position: [Float]; var look_at: [Float] }
        struct S: Decodable { var name: String; var position: [Float]; var normal: [Float]; var up: [Float]? }
        struct File: Decodable { var camera: P; var poses: [String: P]?; var marker_spots: [S]?; var scan_seconds: Double? }
        let f = try JSONDecoder().decode(File.self, from: Data(contentsOf: folder.appendingPathComponent("room.json")))
        func v(_ a: [Float]) throws -> SIMD3<Float> {
            guard a.count == 3 else { throw CocoaError(.fileReadCorruptFile) }
            return SIMD3(a[0], a[1], a[2])
        }
        func pose(_ p: P) throws -> Pose { Pose(position: try v(p.position), lookAt: try v(p.look_at)) }
        return FilmRoom(start: try pose(f.camera),
                        poses: try (f.poses ?? [:]).mapValues(pose),
                        spots: try (f.marker_spots ?? []).map { s in
                            let n = simd_normalize(try v(s.normal))
                            return Spot(name: s.name, position: try v(s.position), normal: n,
                                        up: try s.up.map(v) ?? (abs(n.y) > 0.7 ? [0, 0, -1] : [0, 1, 0]))
                        },
                        scanSeconds: f.scan_seconds ?? 3,
                        folder: folder)
    }

    /// A spot's frame in ARKit's image-anchor convention: y out of the face,
    /// the image's top towards -z.
    static func frame(of spot: Spot) -> simd_float4x4 {
        let y = simd_normalize(spot.normal)
        let up = spot.up - simd_dot(spot.up, y) * y
        let z = -simd_normalize(up)
        let x = simd_cross(y, z)
        return simd_float4x4(SIMD4(x, 0), SIMD4(y, 0), SIMD4(z, 0), SIMD4(spot.position, 1))
    }

    /// A camera pose for a name: a pose in the room, or a view of a marker spot.
    func pose(named name: String) -> Pose? {
        if let p = poses[name] { return p }
        guard let s = spots.first(where: { $0.name == name }) else { return nil }
        if abs(s.normal.y) > 0.7 {
            // A spot on a table: look down at it from the side the room's camera starts on.
            var back = start.position - s.position
            back.y = 0
            let away = simd_length(back) > 0.01 ? simd_normalize(back) : SIMD3<Float>(0, 0, 1)
            return Pose(position: s.position + [0, 0.45, 0] + away * 0.35, lookAt: s.position)
        }
        return Pose(position: s.position + s.normal * 0.6, lookAt: s.position)
    }
}

/// Film mode's scan file: the named anchors' transforms in the room. A
/// device can't read it as an ARWorldMap, so it is never mistaken for one.
struct FilmScanFile: Codable {
    var fisFilmScan = 1
    /// Anchor name → 16 floats, column-major.
    var anchors: [String: [Float]]

    init(anchors: [String: simd_float4x4]) {
        self.anchors = anchors.mapValues { m in [m.columns.0, m.columns.1, m.columns.2, m.columns.3].flatMap { [$0.x, $0.y, $0.z, $0.w] } }
    }

    init?(_ data: Data) {
        guard let f = try? JSONDecoder().decode(FilmScanFile.self, from: data), f.fisFilmScan == 1 else { return nil }
        self = f
    }

    var transforms: [String: simd_float4x4] {
        anchors.compactMapValues { v in
            guard v.count == 16 else { return nil }
            return simd_float4x4(SIMD4(v[0], v[1], v[2], v[3]), SIMD4(v[4], v[5], v[6], v[7]),
                                 SIMD4(v[8], v[9], v[10], v[11]), SIMD4(v[12], v[13], v[14], v[15]))
        }
    }

    func data() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = .sortedKeys
        return try e.encode(self)
    }
}

/// Plays the parts of an ARSession for `ARSceneController` in film mode:
/// tracking, scanning, markers and surfaces, all in a virtual room seen by a
/// camera that a driver moves through a control file.
@MainActor
final class FilmStage {
    enum Event {
        case trackingNormal
        case mapping(ARFrame.WorldMappingStatus)
        case anchor(SessionAnchor)
    }

    /// The room's collision group: surfaces are found in it, never on elements.
    static let roomGroup = CollisionGroup(rawValue: 1 << 20)
    /// How long a session takes to start tracking, as on a phone.
    static let startDelay: TimeInterval = 0.5

    let room: FilmRoom
    private let control: URL?
    private weak var view: ARView?
    private var send: (Event) -> Void = { _ in }
    private let root = AnchorEntity(world: .zero)
    private let camera = PerspectiveCamera()
    private var updates: Cancellable?

    // Session
    private var running = false
    private var sinceStart: TimeInterval = 0
    private var trackingStarted = false
    private var scan: SavedScan?
    private var mapping: ARFrame.WorldMappingStatus = .notAvailable
    /// Seconds the camera has moved since the session started: what a scan needs.
    private(set) var scannedSeconds: Double = 0

    // Markers
    /// One printed sheet; every anchor that uses its image is found with it.
    private struct ShownMarker { var names: [String]; var entity: Entity; var frame: simd_float4x4; var widthM: Float }
    private var shown: [String: ShownMarker] = [:]
    private var tracked: [String: Bool] = [:]

    // Camera
    private var base: FilmRoom.Pose
    private struct Move { var from: FilmRoom.Pose; var to: FilmRoom.Pose; var seconds: Double; var elapsed: Double = 0; var line: Int?; var text: String }
    private var move: Move?
    private var sway = false
    private var clock: Double = 0

    // Control file
    private var linesRead = 0
    private var queue: [(line: Int, text: String)] = []
    private var sinceControlCheck: TimeInterval = 0

    init(room: FilmRoom, control: URL?) {
        self.room = room
        self.control = control
        base = room.start
    }

    /// The stage for this launch: `-FisFilmRoom <name>` turns film mode on.
    /// `test` is built in code; any other name is read from the folder in
    /// `FIS_FILM_ROOM_DIR`. `FIS_FILM_CONTROL` names the control file.
    static func fromLaunch() -> FilmStage? {
        guard let name = UserDefaults.standard.string(forKey: "FisFilmRoom"), !name.isEmpty else { return nil }
        let env = ProcessInfo.processInfo.environment
        let control = env["FIS_FILM_CONTROL"].map { URL(fileURLWithPath: $0) }
        if name == "test" { return FilmStage(room: .test(), control: control) }
        guard let dir = env["FIS_FILM_ROOM_DIR"] else {
            preconditionFailure("Film room \(name) needs FIS_FILM_ROOM_DIR")
        }
        do {
            return FilmStage(room: try .load(folder: URL(fileURLWithPath: dir)), control: control)
        } catch {
            preconditionFailure("Film room \(name) couldn't be read from \(dir): \(error)")
        }
    }

    // MARK: Set-up

    func install(in view: ARView, send: @escaping (Event) -> Void) {
        self.view = view
        self.send = send
        camera.camera.fieldOfViewInDegrees = 63
        root.addChild(camera)
        view.scene.addAnchor(root)
        place(camera: base)
        if let folder = room.folder {
            view.environment.background = .color(UIColor(white: 0.85, alpha: 1))
            Task { await loadRoom(from: folder, into: view) }
        } else {
            view.environment.background = .color(UIColor(red: 0.86, green: 0.88, blue: 0.9, alpha: 1))
            buildTestRoom()
        }
        updates = view.scene.subscribe(to: SceneEvents.Update.self) { [weak self] e in self?.tick(e.deltaTime) }
    }

    private func roomCollision(_ shapes: [ShapeResource]) -> CollisionComponent {
        CollisionComponent(shapes: shapes, isStatic: true, filter: CollisionFilter(group: Self.roomGroup, mask: .all))
    }

    private func buildTestRoom() {
        func box(_ size: SIMD3<Float>, at p: SIMD3<Float>, _ colour: UIColor) {
            let e = ModelEntity(mesh: .generateBox(size: size), materials: [SimpleMaterial(color: colour, roughness: 0.9, isMetallic: false)])
            e.position = p
            e.components.set(roomCollision([.generateBox(size: size)]))
            root.addChild(e)
        }
        let wall = UIColor(red: 0.93, green: 0.92, blue: 0.89, alpha: 1)
        box([8, 0.02, 8], at: [0, -0.01, 0], UIColor(red: 0.62, green: 0.6, blue: 0.57, alpha: 1))
        box([8, 3, 0.04], at: [0, 1.5, -2.2], wall)
        box([0.04, 3, 8], at: [-2.0, 1.5, 0], wall)
        let wood = UIColor(red: 0.55, green: 0.4, blue: 0.27, alpha: 1)
        box([1.4, 0.04, 0.8], at: [0, 0.72, -1.1], wood)
        for x in [-0.62, 0.62] as [Float] {
            for z in [-1.42, -0.78] as [Float] { box([0.05, 0.7, 0.05], at: [x, 0.35, z], wood) }
        }
        let light = DirectionalLight()
        light.light.intensity = 2500
        light.shadow = DirectionalLightComponent.Shadow()
        light.look(at: [0, 0, -1], from: [1.5, 3, 1], relativeTo: nil)
        root.addChild(light)
    }

    /// `room.usdz`, with collision from its meshes, and `environment.exr` as
    /// the sky and the light. A missing environment leaves a plain background.
    private func loadRoom(from folder: URL, into view: ARView) async {
        do {
            let model = try await Entity(contentsOf: folder.appendingPathComponent("room.usdz"))
            var stack: [Entity] = [model]
            while let e = stack.popLast() {
                stack += e.children
                if let mesh = e.components[ModelComponent.self]?.mesh {
                    e.components.set(roomCollision([try await ShapeResource.generateStaticMesh(from: mesh)]))
                }
            }
            root.addChild(model)
        } catch {
            Log.session.error("Film room model couldn't be loaded: \(error, privacy: .public)")
        }
        let exr = folder.appendingPathComponent("environment.exr")
        guard let source = CGImageSourceCreateWithURL(exr as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return }
        do {
            let env = try await EnvironmentResource(equirectangular: image, withName: "film-room")
            view.environment.background = .skybox(env)
            view.environment.lighting.resource = env
        } catch {
            Log.session.error("Film room environment couldn't be loaded: \(error, privacy: .public)")
        }
    }

    // MARK: Session

    func start(markers: [MarkerImage], scan: SavedScan?) {
        running = true
        sinceStart = 0
        trackingStarted = false
        scannedSeconds = 0
        mapping = .notAvailable
        self.scan = scan
        setMarkers(markers)
    }

    func stop() {
        running = false
        tracked.removeAll()
    }

    /// Lays each printed marker at a spot, in file name order, at its printed size.
    func setMarkers(_ markers: [MarkerImage]) {
        for m in shown.values { m.entity.removeFromParent() }
        shown.removeAll()
        tracked.removeAll()
        let sheets = Dictionary(grouping: markers, by: \.file).sorted { $0.key < $1.key }
        for ((file, group), spot) in zip(sheets, room.spots) {
            let m = group[0]
            let w = Float(m.physicalWidthM)
            let h = w * Float(m.image.height) / Float(max(m.image.width, 1))
            var material = UnlitMaterial()
            if let texture = try? TextureResource(image: m.image, options: .init(semantic: .color)) {
                material.color = .init(tint: .white, texture: .init(texture))
            }
            let entity = ModelEntity(mesh: .generatePlane(width: w, depth: h), materials: [material])
            let frame = FilmRoom.frame(of: spot)
            // A sheet of paper: just proud of the surface it lies on.
            var lifted = frame
            lifted.columns.3 += SIMD4(simd_normalize(spot.normal) * 0.0015, 0)
            entity.transform = Transform(matrix: lifted)
            root.addChild(entity)
            shown[file] = ShownMarker(names: group.map(\.name).sorted(), entity: entity, frame: frame, widthM: w)
        }
        if sheets.count > room.spots.count {
            Log.anchors.error("Film room has \(self.room.spots.count) marker spots for \(sheets.count) printed markers")
        }
    }

    // MARK: Camera and surfaces

    var cameraTransform: simd_float4x4 { camera.transformMatrix(relativeTo: nil) }

    private func place(camera pose: FilmRoom.Pose) {
        var p = pose
        if sway {
            // A hand holding a phone: a few millimetres of slow drift.
            p.position += SIMD3(sin(Float(clock) * 1.3) * 0.004, sin(Float(clock) * 1.7) * 0.003, 0)
            p.lookAt += SIMD3(sin(Float(clock) * 0.9) * 0.008, cos(Float(clock) * 1.1) * 0.005, 0)
        }
        camera.look(at: p.lookAt, from: p.position, relativeTo: nil)
    }

    /// The room's surface under a screen point, its y axis out of the surface
    /// and its z axis towards the camera, so a model placed there faces you.
    func surface(at point: CGPoint, in view: ARView) -> simd_float4x4? {
        guard let ray = view.ray(through: point),
              let hit = view.scene.raycast(origin: ray.origin, direction: ray.direction, length: 30,
                                           query: .nearest, mask: Self.roomGroup).first else { return nil }
        let y = simd_normalize(hit.normal)
        let cam = cameraTransform.columns.3
        var toCamera = SIMD3(cam.x, cam.y, cam.z) - hit.position
        toCamera -= simd_dot(toCamera, y) * y
        let z = simd_length(toCamera) > 0.001 ? simd_normalize(toCamera)
            : simd_normalize(simd_cross(abs(y.x) < 0.9 ? [1, 0, 0] : [0, 0, 1], y))
        return simd_float4x4(SIMD4(simd_cross(y, z), 0), SIMD4(y, 0), SIMD4(z, 0), SIMD4(hit.position, 1))
    }

    func surfaceHeight(below p: SIMD3<Float>) -> Float? {
        view?.scene.raycast(origin: p + [0, 0.5, 0], direction: [0, -1, 0], length: 5,
                            query: .nearest, mask: Self.roomGroup).first?.position.y
    }

    // MARK: Driver commands

    /// Runs one control line: `{"camera": {"to", "look_at", "seconds"}}`,
    /// `{"camera": {"spot", "seconds"}}` or `{"hold": bool}`. A camera move
    /// finishes before the next line starts.
    func run(_ text: String, line: Int? = nil) {
        guard let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else {
            return finished(line, text, error: "not a JSON object")
        }
        if let hold = object["hold"] as? Bool {
            sway = hold
            return finished(line, text, error: nil)
        }
        guard let c = object["camera"] as? [String: Any] else { return finished(line, text, error: "no camera or hold") }
        func vector(_ key: String) -> SIMD3<Float>? {
            guard let a = c[key] as? [Double], a.count == 3 else { return nil }
            return SIMD3(Float(a[0]), Float(a[1]), Float(a[2]))
        }
        let target: FilmRoom.Pose
        if let name = c["spot"] as? String {
            guard let p = room.pose(named: name) else { return finished(line, text, error: "no spot or pose \(name)") }
            target = p
        } else if let to = vector("to"), let at = vector("look_at") {
            target = FilmRoom.Pose(position: to, lookAt: at)
        } else {
            return finished(line, text, error: "camera needs spot, or to and look_at")
        }
        move = Move(from: base, to: target, seconds: max(0, (c["seconds"] as? Double) ?? 1), line: line, text: text)
    }

    private func finished(_ line: Int?, _ text: String, error: String?) {
        if let error { Log.session.error("Film control line \(line ?? 0): \(error, privacy: .public)") }
        guard let line, let control else { return }
        var done: [String: Any] = ["line": line, "ran": text, "time": ISO8601DateFormatter().string(from: Date())]
        if let error { done["error"] = error }
        guard let data = try? JSONSerialization.data(withJSONObject: done, options: .sortedKeys) else { return }
        try? (data + Data("\n".utf8)).write(to: URL(fileURLWithPath: control.path + ".done"), options: .atomic)
    }

    private func readControl() {
        guard let control, let text = try? String(contentsOf: control, encoding: .utf8) else { return }
        // Only whole lines: a line still being written has no newline yet.
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).dropLast()
        guard lines.count > linesRead else { return }
        for (i, l) in lines.enumerated().dropFirst(linesRead) {
            let t = l.trimmingCharacters(in: .whitespaces)
            if !t.isEmpty { queue.append((i + 1, t)) }
        }
        linesRead = lines.count
    }

    // MARK: Frames

    private func tick(_ dt: TimeInterval) {
        clock += dt
        sinceControlCheck += dt
        if sinceControlCheck >= 0.1 {
            sinceControlCheck = 0
            readControl()
        }
        if move == nil, !queue.isEmpty {
            let next = queue.removeFirst()
            run(next.text, line: next.line)
        }
        if var m = move {
            m.elapsed += dt
            let t = Float(m.seconds > 0 ? min(1, m.elapsed / m.seconds) : 1)
            let e = t * t * (3 - 2 * t)  // ease in and out
            base = FilmRoom.Pose(position: simd_mix(m.from.position, m.to.position, SIMD3(repeating: e)),
                                 lookAt: simd_mix(m.from.lookAt, m.to.lookAt, SIMD3(repeating: e)))
            if running { scannedSeconds += dt }
            if t >= 1 {
                move = nil
                finished(m.line, m.text, error: nil)
            } else {
                move = m
            }
        }
        place(camera: base)
        guard running else { return }
        sinceStart += dt
        if !trackingStarted, sinceStart >= Self.startDelay { beginTracking() }
        guard trackingStarted else { return }
        updateMapping()
        updateMarkers()
    }

    private func beginTracking() {
        trackingStarted = true
        // Restored anchors first, then tracking: the order ARKit reports a relocalisation in.
        switch scan?.content {
        case .film(let anchors)?:
            for (name, t) in anchors { restore(name: name, transform: t) }
        case .worldMap(let map)?:
            for a in map.anchors { restore(name: a.name, transform: a.transform) }
        case nil:
            break
        }
        send(.trackingNormal)
        setMapping(scan != nil ? .mapped : .limited)
    }

    private func restore(name: String?, transform: simd_float4x4) {
        guard let id = ARSceneController.anchorId(fromName: name) else { return }
        send(.anchor(SessionAnchor(film: .restored, anchorId: id, isTracked: true, transform: transform)))
    }

    /// Weak, then building after half the room's scan time of camera
    /// movement, then good after all of it.
    private func updateMapping() {
        guard scan == nil else { return }
        if scannedSeconds >= room.scanSeconds {
            setMapping(.mapped)
        } else if scannedSeconds >= room.scanSeconds / 2 {
            setMapping(.extending)
        }
    }

    private func setMapping(_ s: ARFrame.WorldMappingStatus) {
        guard mapping != s else { return }
        mapping = s
        send(.mapping(s))
    }

    /// A marker is found when its centre is on screen, it is within fifteen
    /// times its width of the camera (2.7 m for an 18 cm marker, at least
    /// 0.5 m), and it faces the camera within 60°.
    private func updateMarkers() {
        guard let view else { return }
        let cam = cameraTransform
        let camPos = SIMD3(cam.columns.3.x, cam.columns.3.y, cam.columns.3.z)
        let forward = -SIMD3(cam.columns.2.x, cam.columns.2.y, cam.columns.2.z)
        let screen = view.bounds.insetBy(dx: view.bounds.width * 0.05, dy: view.bounds.height * 0.1)
        for (file, m) in shown {
            let p = SIMD3(m.frame.columns.3.x, m.frame.columns.3.y, m.frame.columns.3.z)
            let normal = SIMD3(m.frame.columns.1.x, m.frame.columns.1.y, m.frame.columns.1.z)
            let toCamera = camPos - p
            let d = simd_length(toCamera)
            var found = d > 0 && d <= max(0.5, 15 * m.widthM)
                && simd_dot(normal, toCamera / d) >= 0.5
                && simd_dot(forward, -toCamera / d) > 0
            if found { found = view.project(p).map { screen.contains($0) } ?? false }
            if (tracked[file] ?? false) != found {
                tracked[file] = found
                Log.anchors.info("Film marker \(file, privacy: .public) \(found ? "tracked" : "lost", privacy: .public)")
                for name in m.names {
                    send(.anchor(SessionAnchor(film: .marker, anchorId: name, isTracked: found, transform: m.frame)))
                }
            }
        }
    }
}
#endif
