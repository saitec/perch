// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Sees the screen: one picture for Claude, or a stream of them for a phone.
//  Nothing is ever written to disk.

import AppKit
import CoreImage
import ImageIO
import ScreenCaptureKit

enum Eyes {
    static var isAllowed: Bool { CGPreflightScreenCaptureAccess() }
    @MainActor static func ask() { CGRequestScreenCaptureAccess() }

    /// The main screen as a picture no wider than `width`.
    static func look(width: Int) async throws -> CGImage {
        guard isAllowed else { await ask(); throw Oops("Perch needs Screen Recording to see. It's in Settings, under Privacy & Security.") }
        let (filter, settings) = try await plan(width)
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: settings)
    }

    /// One window, even when others cover it.
    static func look(_ target: Target, width: Int) async throws -> CGImage {
        guard isAllowed else { await ask(); throw Oops("Perch needs Screen Recording to see. It's in Settings, under Privacy & Security.") }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let window = content.windows.first(where: { $0.windowID == target.window }) else { throw Oops("That window is gone. Look again.") }
        let settings = SCStreamConfiguration()
        settings.width = min(width, Int(window.frame.width * 2))
        settings.height = max(1, Int(Double(settings.width) * window.frame.height / max(window.frame.width, 1)))
        (settings.showsCursor, settings.ignoreShadowsSingleWindow) = (false, true)
        return try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: settings)
    }

    static func plan(_ width: Int) async throws -> (SCContentFilter, SCStreamConfiguration) {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }) ?? content.displays.first else { throw Oops("No screen is on.") }
        let settings = SCStreamConfiguration()
        settings.width = min(width, display.width * 2)
        settings.height = settings.width * display.height / max(display.width, 1)
        settings.showsCursor = true
        settings.minimumFrameInterval = CMTime(value: 1, timescale: 20)
        settings.pixelFormat = kCVPixelFormatType_32BGRA
        settings.queueDepth = 3
        return (SCContentFilter(display: display, excludingWindows: content.windows.filter { $0.title == Island.light }), settings)
    }

    static func jpeg(_ picture: CGImage, _ quality: Double) -> Data? {
        let data = NSMutableData()
        guard let out = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(out, picture, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(out) ? data as Data : nil
    }
    static func fit(_ picture: CGImage, _ side: Int) -> CGImage? {
        let scale = min(1, Double(side) / Double(max(picture.width, picture.height, 1)))
        let width = max(1, Int(Double(picture.width) * scale)), height = max(1, Int(Double(picture.height) * scale))
        guard let page = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        page.interpolationQuality = .high
        page.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        return page.makeImage()
    }
}

/// The screen for one phone. It keeps only the newest picture: when the
/// network is slow the phone sees fewer pictures, never old ones.
final class Watcher: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "perch.watcher", qos: .userInteractive)
    private let painter = CIContext(options: [.cacheIntermediates: false])
    private let send: @Sendable (Data) -> Void, ended: @Sendable (String) -> Void
    private var stream: SCStream?
    // Both only on the queue.
    private var waiting: CIImage?
    private var isReady = true

    init(send: @escaping @Sendable (Data) -> Void, ended: @escaping @Sendable (String) -> Void) { (self.send, self.ended) = (send, ended) }

    func start(width: Int) async throws {
        guard Eyes.isAllowed else { await Eyes.ask(); throw Oops("Turn on Screen Recording for Perch on the Mac first.") }
        let (filter, settings) = try await Eyes.plan(min(max(width, 400), 2000))
        let stream = SCStream(filter: filter, configuration: settings, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try await stream.startCapture()
        self.stream = stream
    }
    func stop() { let old = stream; stream = nil; Task { try? await old?.stopCapture() } }

    /// The phone has the last one.
    func seen() { queue.async { [self] in isReady = true; if let next = waiting { waiting = nil; push(next) } } }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, let buffer = sample.imageBuffer,
              let facts = (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
              let raw = facts[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete else { return }
        let picture = CIImage(cvImageBuffer: buffer)
        if isReady { push(picture) } else { waiting = picture }
    }
    private func push(_ picture: CIImage) {
        guard let data = painter.jpegRepresentation(of: picture, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.55]) else { return }
        isReady = false
        send(data)
    }
    func stream(_ stream: SCStream, didStopWithError error: any Error) { if self.stream != nil { ended(error.localizedDescription) } }
}
