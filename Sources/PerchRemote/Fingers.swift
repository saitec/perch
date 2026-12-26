// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The two things SwiftUI can't do alone: count fingers, and read a code.

import PerchKit
import SwiftUI

#if os(iOS)
    import AVFoundation
    import UIKit

    struct PadView: UIViewRepresentable {
        let send: (Touch) -> Void
        func makeUIView(context: Context) -> Pad { let pad = Pad(); pad.send = send; pad.isMultipleTouchEnabled = true; return pad }
        func updateUIView(_ pad: Pad, context: Context) { pad.send = send }
        static func dismantleUIView(_ pad: Pad, coordinator: ()) { pad.letGo() }
    }
    final class Pad: UIView {
        var send: (Touch) -> Void = { _ in }
        private var fingers = Set<UITouch>(), most = 0, began = Date.now, walked = 0.0, isHolding = false, waiting: Task<Void, Never>?
        private var last: (at: Date, count: Int)?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            if fingers.isEmpty { (began, walked, most) = (.now, 0, 0) }
            fingers.formUnion(touches)
            most = max(most, fingers.count)
            waiting?.cancel()
            guard fingers.count == 1 else { return }
            waiting = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(420))
                guard !Task.isCancelled, let self, fingers.count == 1, walked < 6 else { return }
                isHolding = true
                send(.hold(true))
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            let steps = touches.map { touch in let (now, was) = (touch.preciseLocation(in: self), touch.precisePreviousLocation(in: self)); return CGPoint(x: now.x - was.x, y: now.y - was.y) }
            let count = Double(max(steps.count, 1)), dx = steps.reduce(0) { $0 + $1.x } / count, dy = steps.reduce(0) { $0 + $1.y } / count, far = hypot(dx, dy)
            walked += far
            if walked >= 6 { waiting?.cancel() }
            // Slow is exact, fast crosses the screen.
            if fingers.count >= 2 { send(.scroll(dx: dx * 2.2, dy: dy * 2.2)) } else if most < 2 { let speed = 1.3 + min(far / 9, 2.4); send(.move(dx: dx * speed, dy: dy * speed)) }
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            fingers.subtract(touches)
            guard fingers.isEmpty else { return }
            waiting?.cancel()
            if isHolding { return letGo() }
            guard walked < 8, Date.now.timeIntervalSince(began) < 0.35 else { return last = nil }
            let count = most == 1 && last.map { Date.now.timeIntervalSince($0.at) < 0.35 } == true ? min(last!.count + 1, 3) : 1
            last = most == 1 ? (.now, count) : nil
            send(.click(right: most >= 2, count: count))
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { fingers.subtract(touches); waiting?.cancel(); if fingers.isEmpty { letGo() } }
        func letGo() { if isHolding { isHolding = false; send(.hold(false)) } }
    }

    struct ScanPage: View {
        let found: (String) -> Void
        @State private var isDenied = false
        @Environment(\.dismiss) private var dismiss
        @Environment(\.openURL) private var openURL
        var body: some View {
            ZStack {
                Color.black
                if isDenied {
                    VStack(spacing: 18) {
                        Text("Perch needs the camera to read the code.").multilineTextAlignment(.center)
                        Button("Open Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                    }
                    .padding(30)
                } else {
                    Camera(found: found, denied: { isDenied = true })
                    RoundedRectangle(cornerRadius: 34, style: .continuous).stroke(.white, lineWidth: 4).frame(width: 250, height: 250)
                }
            }
            .ignoresSafeArea().overlay(alignment: .topTrailing) { Button("Close") { dismiss() }.padding(20) }.foregroundStyle(.white).tint(.white)
        }
    }
    private struct Camera: UIViewRepresentable {
        let found: (String) -> Void, denied: () -> Void
        func makeUIView(context: Context) -> Eye { let eye = Eye(); (eye.found, eye.denied) = (found, denied); eye.start(); return eye }
        func updateUIView(_ eye: Eye, context: Context) {}
        static func dismantleUIView(_ eye: Eye, coordinator: ()) { eye.stop() }
    }
    private final class Eye: UIView, @preconcurrency AVCaptureMetadataOutputObjectsDelegate {
        nonisolated(unsafe) private let session = AVCaptureSession()
        var found: (String) -> Void = { _ in }, denied: () -> Void = {}
        private var isDone = false
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

        func start() {
            Task {
                guard await AVCaptureDevice.requestAccess(for: .video), let camera = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) else { return denied() }
                let output = AVCaptureMetadataOutput()
                session.addInput(input)
                guard session.canAddOutput(output) else { return denied() }
                session.addOutput(output)
                output.setMetadataObjectsDelegate(self, queue: .main)
                output.metadataObjectTypes = [.qr]
                if let layer = layer as? AVCaptureVideoPreviewLayer { layer.session = session; layer.videoGravity = .resizeAspectFill }
                // Starting blocks, so it does that somewhere else.
                DispatchQueue.global(qos: .userInitiated).async { [self] in session.startRunning() }
            }
        }
        func stop() { DispatchQueue.global().async { [self] in session.stopRunning() } }
        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            // Other codes on the desk are ignored.
            guard !isDone, let text = objects.lazy.compactMap({ ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }).first(where: { $0.hasPrefix("perch://") }) else { return }
            isDone = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            found(text)
        }
    }
#else
    /// On a Mac there's one finger, the mouse. Enough to try the page.
    struct PadView: View {
        let send: (Touch) -> Void
        @State private var was = CGSize.zero
        var body: some View {
            Color.clear.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                send(.move(dx: drag.translation.width - was.width, dy: drag.translation.height - was.height))
                was = drag.translation
            }.onEnded { _ in if was == .zero { send(.click(right: false, count: 1)) }; was = .zero })
        }
    }
#endif
