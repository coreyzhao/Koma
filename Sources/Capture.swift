import AppKit
@preconcurrency import ScreenCaptureKit
import VideoToolbox

struct ReadingArea {
    let screen: NSScreen
    let frame: CGRect

    var displayRect: CGRect {
        CGRect(
            x: frame.minX - screen.frame.minX, y: screen.frame.maxY - frame.maxY,
            width: frame.width, height: frame.height)
    }

    @MainActor var desktopRect: CGRect {
        CGRect(
            x: frame.minX, y: (NSScreen.screens.first?.frame.maxY ?? 0) - frame.maxY,
            width: frame.width, height: frame.height)
    }
}

enum CaptureError: LocalizedError {
    case outsideWindow
    case moved
    case missingImage

    var errorDescription: String? {
        switch self {
        case .outsideWindow: "Drag inside one window, keeping the whole selection over the manga."
        case .moved: "The reading area changed or was covered. Start again to select the manga."
        case .missingImage: "Koma couldn’t see the page. Check screen recording access and try again."
        }
    }
}

@MainActor
final class Capture: NSObject, @preconcurrency SCStreamOutput, SCStreamDelegate {
    var onChange: (CGImage) -> Void = { _ in }
    var onError: (Error) -> Void = { _ in }
    private var stream: SCStream?
    private var monitor: Task<Void, Never>?
    private var previous: GrayImage?
    private var target: (id: CGWindowID, rect: CGRect)?

    func start(_ area: ReadingArea) async throws {
        let rect = area.desktopRect
        guard let id = Self.frontWindow(over: rect) else { throw CaptureError.outsideWindow }
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        try Task.checkCancellation()
        guard let display = content.displays.first(where: { $0.displayID == area.screen.cgDirectDisplayID }),
            let window = content.windows.first(where: { $0.windowID == id }),
            window.frame.contains(rect)
        else {
            throw CaptureError.outsideWindow
        }

        target = (id, rect)
        let filter = SCContentFilter(display: display, including: [window])
        let config = SCStreamConfiguration()
        let scale = min(area.screen.backingScaleFactor, 2400 / max(rect.width, rect.height))
        config.width = Int(rect.width * scale)
        config.height = Int(rect.height * scale)
        config.sourceRect = area.displayRect
        config.ignoreShadowsDisplay = true
        config.showsCursor = false
        config.minimumFrameInterval = CMTime(value: 1, timescale: 6)
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.queueDepth = 3
        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        self.stream = stream
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: .main)
        try await stream.startCapture()
        if Task.isCancelled {
            try? await stream.stopCapture()
            return
        }

        monitor = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(650))
                guard !Task.isCancelled else { return }
                if Self.frontWindow(over: rect) != id {
                    self?.onError(CaptureError.moved)
                    return
                }
            }
        }
    }

    private static func frontWindow(over rect: CGRect) -> CGWindowID? {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        guard let windows = list as? [[String: Any]] else { return nil }
        for entry in windows {
            guard entry[kCGWindowLayer as String] as? Int == 0,
                entry[kCGWindowOwnerPID as String] as? pid_t != ProcessInfo.processInfo.processIdentifier,
                let bounds = entry[kCGWindowBounds as String] as? [String: CGFloat],
                let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                frame.intersects(rect)
            else { continue }
            return frame.contains(rect) ? entry[kCGWindowNumber as String] as? CGWindowID : nil
        }
        return nil
    }

    func stop() {
        monitor?.cancel()
        monitor = nil
        stream?.stopCapture(completionHandler: nil)
        stream = nil
        previous = nil
        target = nil
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard stream === self.stream, buffer.isValid,
            let metadata = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]],
            metadata.first?[.status] as? Int == SCFrameStatus.complete.rawValue,
            let pixels = buffer.imageBuffer
        else { return }
        var image: CGImage?
        guard VTCreateCGImageFromCVPixelBuffer(pixels, options: nil, imageOut: &image) == noErr,
            let image
        else {
            onError(CaptureError.missingImage)
            return
        }
        let thumbnail = GrayImage(image, limit: 112)
        if let previous, !thumbnail.changed(from: previous) { return }
        guard let target, Self.frontWindow(over: target.rect) == target.id else {
            onError(CaptureError.moved)
            return
        }
        previous = thumbnail
        onChange(image)
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in
            if stream === self.stream { onError(error) }
        }
    }
}
