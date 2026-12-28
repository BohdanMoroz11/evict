import AVFoundation
import SwiftUI

/// The camera, looking for any QR code or barcode. Calls `found` for every code it sees.
struct CodeScanner: View {
    let found: (String) -> Void
    @State private var allowed: Bool?

    var body: some View {
        Group {
            switch allowed {
            case true?: CameraPreview(found: found)
            case false?:
                VStack(spacing: 12) {
                    Text("Evict needs the camera to scan the code.")
                    Button("Open Settings") {
                        UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
                    }
                }
                .padding()
            case nil: ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        .task { allowed = await AVCaptureDevice.requestAccess(for: .video) }
    }
}

private struct CameraPreview: UIViewRepresentable {
    let found: (String) -> Void

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.found = found
        view.start()
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) { view.found = found }

    static func dismantleUIView(_ view: PreviewView, coordinator: ()) { view.camera.stop() }
}

/// Starting and stopping a capture session blocks, so it happens on its own queue.
private final class Camera: @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "evict.camera")

    func start() { queue.async { self.session.startRunning() } }
    func stop() { queue.async { self.session.stopRunning() } }
}

private final class PreviewView: UIView, AVCaptureMetadataOutputObjectsDelegate {
    let camera = Camera()
    var found: ((String) -> Void)?

    override static var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    func start() {
        let output = AVCaptureMetadataOutput()
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              camera.session.canAddInput(input), camera.session.canAddOutput(output) else { return }
        camera.session.addInput(input)
        camera.session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        let wanted: [AVMetadataObject.ObjectType] = [
            .qr, .microQR, .aztec, .dataMatrix, .pdf417, .ean13, .ean8, .upce, .code128, .code39,
        ]
        output.metadataObjectTypes = wanted.filter(output.availableMetadataObjectTypes.contains)
        let preview = layer as! AVCaptureVideoPreviewLayer
        preview.session = camera.session
        preview.videoGravity = .resizeAspectFill
        camera.start()
    }

    nonisolated func metadataOutput(
        _ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        let codes = objects.compactMap { ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }
        // Delivered on the main queue, as asked for above.
        MainActor.assumeIsolated { codes.forEach { found?($0) } }
    }
}
