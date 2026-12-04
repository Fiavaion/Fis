import FisAR
import Foundation
import QuartzCore
import RealityKit
#if canImport(GLTFKit2)
import GLTFKit2
import SceneKit

/// GLB/glTF support (PRD A2), the one place the app uses its single
/// third-party component. Static models are shown by GLTFKit2's RealityKit
/// loader. That loader has no animation or skinning, so an animated model
/// goes through GLTFKit2's SceneKit scene and SceneKit's USDZ export
/// instead, and RealityKit plays the result natively.
@MainActor
enum GLBSupport {
    static func install() {
        GLTFLoading.loader = { url in try await GLTFRealityKitLoader.load(from: url) }
        GLTFLoading.converter = { source, clip, output in try await convert(source, clipIndex: clip, to: output) }
    }

    enum Failure: Error { case noScene, noAnimation, exportFailed }

    /// Writes `source` as USDZ with one animation. USD has a single timeline,
    /// so a file with several clips keeps the one asked for.
    static func convert(_ source: URL, clipIndex: Int, to output: URL) async throws {
        let asset = try GLTFAsset(url: source, options: [:])
        // SceneKit's exporter has written keyframes on a slower timeline than
        // the source (60 fps frames read back at USD's default 24). Rather
        // than trust a constant, export, measure, and export again retimed.
        var stretch = 1.0
        for attempt in 0..<2 {
            let scenes = GLTFSCNSceneSource(asset: asset)
            guard let scene = scenes.defaultScene ?? scenes.scenes.first else { throw Failure.noScene }
            guard scenes.animations.indices.contains(clipIndex) else { throw Failure.noAnimation }
            let original = scenes.animations[clipIndex].animationPlayer.animation
            let seconds = original.duration
            let timing = CAAnimation(scnAnimation: original)
            holdRestPose(timing, in: scene)
            retime(timing, dividingBy: stretch)
            let animation = SCNAnimation(caAnimation: timing)
            animation.usesSceneTimeBase = false
            animation.repeatCount = .greatestFiniteMagnitude
            let player = SCNAnimationPlayer(animation: animation)
            scene.rootNode.addAnimationPlayer(player, forKey: "clip")
            player.play()

            try? FileManager.default.removeItem(at: output)
            guard scene.write(to: output, options: nil, delegate: nil, progressHandler: nil) else { throw Failure.exportFailed }
            guard seconds > 0, let exported = try await Entity(contentsOf: output).availableAnimations.first?.definition.duration,
                  exported > 0 else { throw Failure.noAnimation }
            let ratio = exported / seconds
            if abs(ratio - 1) < 0.05 || attempt == 1 { return }
            stretch = ratio
        }
    }

    /// A clip often animates only some properties of some joints (rotations,
    /// say, and no positions). The exported skeleton animation treats what
    /// is missing as zero, which crumples the model, so every joint property
    /// the clip leaves alone is pinned at its rest value.
    private static func holdRestPose(_ timing: CAAnimation, in scene: SCNScene) {
        guard let group = timing as? CAAnimationGroup else { return }
        var animated = Set((group.animations ?? []).compactMap { ($0 as? CAPropertyAnimation)?.keyPath })
        var bones = Set<SCNNode>()
        scene.rootNode.enumerateHierarchy { node, _ in bones.formUnion(node.skinner?.bones ?? []) }
        var holds: [CAAnimation] = []
        for bone in bones {
            guard let name = bone.name else { continue }
            let rest: [(String, NSValue)] = [
                ("position", NSValue(scnVector3: bone.position)),
                ("orientation", NSValue(scnVector4: bone.orientation)),
                ("scale", NSValue(scnVector3: bone.scale)),
            ]
            for (property, value) in rest where animated.insert("/\(name).\(property)").inserted {
                let hold = CAKeyframeAnimation(keyPath: "/\(name).\(property)")
                hold.values = [value, value]
                hold.keyTimes = [0, 1]
                hold.duration = group.duration
                holds.append(hold)
            }
        }
        group.animations = (group.animations ?? []) + holds
    }

    private static func retime(_ animation: CAAnimation, dividingBy k: Double) {
        guard k != 1 else { return }
        animation.duration /= k
        animation.beginTime /= k
        (animation as? CAAnimationGroup)?.animations?.forEach { retime($0, dividingBy: k) }
    }
}
#else
@MainActor
enum GLBSupport {
    static func install() {}
}
#endif
