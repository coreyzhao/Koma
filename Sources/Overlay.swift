import AppKit

private final class Overlay: NSPanel {
    override var canBecomeKey: Bool { !ignoresMouseEvents }

    init(frame: CGRect, content: NSView, interactive: Bool) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        hasShadow = false
        backgroundColor = .clear
        level = interactive ? .screenSaver : .floating
        ignoresMouseEvents = !interactive
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        contentView = content
        isReleasedWhenClosed = false
    }
}

@MainActor
final class AreaPicker {
    private var windows: [Overlay] = []

    func present(_ completion: @escaping (ReadingArea?) -> Void) {
        for screen in NSScreen.screens {
            let view = SelectionView(frame: CGRect(origin: .zero, size: screen.frame.size))
            view.complete = { [weak self] rect in
                guard let self else { return }
                for panel in windows { panel.orderOut(nil) }
                windows.removeAll()
                completion(rect.map { ReadingArea(screen: screen, frame: $0) })
            }
            let window = Overlay(frame: screen.frame, content: view, interactive: true)
            windows.append(window)
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(view)
        }
    }
}

private final class SelectionView: NSView {
    var complete: ((CGRect?) -> Void)?
    private var start = CGPoint.zero
    private var selection = CGRect.zero
    private var prompt = "Drag over the manga column   ·   Esc to cancel"

    override var acceptsFirstResponder: Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        start = event.locationInWindow
        selection = .zero
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let end = event.locationInWindow
        selection =
            CGRect(x: start.x, y: start.y, width: end.x - start.x, height: end.y - start.y)
            .standardized.intersection(bounds).integral
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        mouseDragged(with: event)
        guard selection.width >= 90, selection.height >= 70 else {
            prompt = "Drag a larger area around the manga   ·   Esc to cancel"
            needsDisplay = true
            return
        }
        complete?(window?.convertToScreen(selection))
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { complete?(nil) }
    }

    override func cancelOperation(_ sender: Any?) { complete?(nil) }
    override func rightMouseDown(with event: NSEvent) { complete?(nil) }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.38).setFill()
        bounds.fill()
        if !selection.isEmpty {
            selection.fill(using: .clear)
            NSColor.white.setStroke()
            let border = NSBezierPath(rect: selection.insetBy(dx: -1, dy: -1))
            border.lineWidth = 2
            border.stroke()
            return
        }

        let label = NSAttributedString(
            string: prompt,
            attributes: [
                .font: NSFont.systemFont(ofSize: 15, weight: .medium), .foregroundColor: NSColor.white,
            ])
        let size = label.size()
        let point = CGPoint(x: bounds.midX - size.width / 2, y: bounds.maxY - 94)
        let rect = CGRect(origin: point, size: size).insetBy(dx: -20, dy: -12)
        NSColor.black.withAlphaComponent(0.85).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 22, yRadius: 22).fill()
        label.draw(at: point)
    }
}

@MainActor
final class Highlight: NSView {
    private var panel: Overlay?
    private var bubble: CGRect?
    private var line: CGRect?

    override var isFlipped: Bool { true }

    func show(in area: ReadingArea) {
        panel = Overlay(frame: area.frame, content: self, interactive: false)
        panel?.orderFrontRegardless()
    }

    func mark(_ phrase: Bubble?, at location: Int = 0, imageSize: CGSize = .zero) {
        if let phrase {
            let scale = CGAffineTransform(scaleX: bounds.width / imageSize.width, y: bounds.height / imageSize.height)
            bubble = phrase.box.applying(scale).insetBy(dx: -7, dy: -6)
            line = phrase.line(at: location).applying(scale).insetBy(dx: -3, dy: -1)
        } else {
            bubble = nil
            line = nil
        }
        needsDisplay = true
    }

    func hide() {
        mark(nil)
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
    }

    override func draw(_ dirtyRect: NSRect) {
        bounds.fill(using: .clear)
        let corners = NSBezierPath()
        for x in [bounds.minX + 2, bounds.maxX - 2] {
            for y in [bounds.minY + 2, bounds.maxY - 2] {
                corners.move(to: CGPoint(x: x, y: y + (y < bounds.midY ? 13 : -13)))
                corners.line(to: CGPoint(x: x, y: y))
                corners.line(to: CGPoint(x: x + (x < bounds.midX ? 13 : -13), y: y))
            }
        }
        corners.lineWidth = 2.5
        NSColor.systemOrange.setStroke()
        corners.stroke()
        guard let bubble, let line else { return }
        let outline = NSBezierPath(roundedRect: bubble, xRadius: 10, yRadius: 10)
        NSColor.white.withAlphaComponent(0.85).setStroke()
        outline.lineWidth = 5
        outline.stroke()
        NSColor(calibratedRed: 0.96, green: 0.32, blue: 0.07, alpha: 1).setStroke()
        outline.lineWidth = 2.5
        outline.stroke()
        NSColor.systemYellow.withAlphaComponent(0.42).setFill()
        NSBezierPath(roundedRect: line, xRadius: 5, yRadius: 5).fill()
    }
}
