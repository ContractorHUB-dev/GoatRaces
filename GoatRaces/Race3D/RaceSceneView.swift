import SceneKit
import SwiftUI

/// Hosts the race scene. The controller drives everything from the render loop.
struct RaceSceneView: UIViewRepresentable {
    let controller: RaceSceneController

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero, options: nil)
        view.scene = controller.scene
        view.pointOfView = controller.cameraNode
        view.delegate = controller
        view.isPlaying = true
        view.rendersContinuously = true
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.backgroundColor = .black
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {}
}
