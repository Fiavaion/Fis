#if canImport(SwiftUI) && os(iOS)
import AVKit
import FisAR
import FisCore
import QuickLookThumbnailing
import RealityKit
import SwiftUI
import UIKit

/// What an imported file looks like, before the author accepts it (PRD A2):
/// a model you can turn, with its animation playing; the image; the video.
struct ImportPreview: View {
    let kind: ElementKind
    let url: URL

    var body: some View {
        Group {
            switch kind {
            case .model:
                ModelPreview(url: url)
                    .accessibilityLabel("Preview of the model. Drag to turn it.")
            case .image:
                if let image = UIImage(contentsOfFile: url.path) {
                    Image(uiImage: image).resizable().scaledToFit().accessibilityLabel("Preview of the image")
                }
            case .video:
                VideoPreview(url: url)
            default:
                EmptyView()
            }
        }
        .frame(height: 240)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .listRowInsets(EdgeInsets())
    }
}

/// One player for as long as the preview is on screen, stopped when it goes.
private struct VideoPreview: View {
    let url: URL
    @State private var player: AVPlayer?

    var body: some View {
        VideoPlayer(player: player)
            .onAppear { player = AVPlayer(url: url) }
            .onDisappear { player?.pause(); player = nil }
    }
}

/// A small RealityKit view with no camera feed, showing one model on a
/// plain background. Dragging sideways turns the model.
struct ModelPreview: UIViewRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        view.environment.background = .color(.secondarySystemBackground)
        let camera = PerspectiveCamera()
        camera.look(at: .zero, from: [0, 0.35, 1.9], relativeTo: nil)
        context.coordinator.anchor.addChild(camera)
        view.scene.addAnchor(context.coordinator.anchor)
        view.addGestureRecognizer(UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:))))
        context.coordinator.show(url)
        return view
    }

    func updateUIView(_ view: ARView, context: Context) {
        context.coordinator.show(url)
    }

    @MainActor
    final class Coordinator: NSObject {
        let anchor = AnchorEntity(world: .zero)
        private var pivot: Entity?
        private var shown: URL?
        private var yaw: Float = .pi / 5

        func show(_ url: URL) {
            guard url != shown else { return }
            shown = url
            Task {
                guard let next = try? await EntityFactory.previewModel(url), shown == url else { return }
                pivot?.removeFromParent()
                next.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0])
                anchor.addChild(next)
                pivot = next
                if let model = next.children.first, let clip = model.availableAnimations.first {
                    model.playAnimation(clip.repeat())
                }
            }
        }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            yaw += Float(g.translation(in: g.view).x) * 0.01
            g.setTranslation(.zero, in: g.view)
            pivot?.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0])
        }
    }
}

/// A thumbnail of a bundle file for the scene list (PRD A12), made by
/// Quick Look, which knows USDZ, images and video. Other kinds, and files
/// it can't draw, show the element's symbol.
struct AssetThumbnail: View {
    let url: URL?
    let symbol: String
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: symbol).font(.title3).foregroundStyle(.secondary)
            }
        }
        .frame(width: 44, height: 44)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityHidden(true)
        .task(id: url) {
            guard let url else { image = nil; return }
            let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 88, height: 88),
                                                       scale: 2, representationTypes: .thumbnail)
            image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).uiImage
        }
    }
}
#endif
