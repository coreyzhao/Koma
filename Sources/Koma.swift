import SwiftUI

@main
@MainActor
final class Koma: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let reader = Reader()
    private let picker = AreaPicker()
    private let panel = NSPanel(
        contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel],
        backing: .buffered, defer: false)
    private var home: CGPoint?
    private var selecting = false

    static func main() {
        let app = NSApplication.shared
        let delegate = Koma()
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit Koma", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(withTitle: "Koma", action: nil, keyEquivalent: "").submenu = appMenu
        NSApp.mainMenu = menu
        panel.title = "Koma"
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.titlebarSeparatorStyle = .none
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = NSColor(red: 0.99, green: 0.98, blue: 0.95, alpha: 1)
        panel.delegate = self
        reader.onStop = { [weak self] error in
            self?.showSetup()
            if let error { self?.alert(error.localizedDescription) }
        }
        showSetup()
    }

    private func setContent(_ view: some View) {
        let host = NSHostingView(rootView: view)
        host.safeAreaRegions = []
        let size = host.intrinsicContentSize
        panel.contentView = host
        panel.setFrame(CGRect(origin: panel.frame.origin, size: size), display: true)
    }

    private func showSetup() {
        panel.level = .floating
        setContent(Setup(reader: reader, start: start, sample: sample))
        if let home {
            panel.setFrameOrigin(home)
        } else {
            panel.center()
        }
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func sample() {
        guard let url = Bundle.main.url(forResource: "Sample", withExtension: "html"),
            NSWorkspace.shared.open(url)
        else {
            alert("The sample page couldn’t open. Check your default browser.")
            return
        }
        if let screen = panel.screen {
            let visible = screen.visibleFrame
            panel.setFrameTopLeftPoint(CGPoint(x: visible.maxX - panel.frame.width - 16, y: visible.maxY - 20))
        }
    }

    private func start() {
        guard !selecting, !reader.running else { return }
        reader.stopPreview()
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            let prompt = NSAlert()
            prompt.messageText = "Allow Koma to see the manga"
            prompt.informativeText =
                "In System Settings, turn on Koma under Screen & System Audio Recording. Reopen Koma if macOS asks. Koma only reads while you run it. Nothing is saved or uploaded."
            prompt.addButton(withTitle: "Open Settings")
            prompt.addButton(withTitle: "Cancel")
            if prompt.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(
                    URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
            }
            return
        }
        home = panel.frame.origin
        panel.orderOut(nil)
        selecting = true
        picker.present { [weak self] area in
            guard let self else { return }
            selecting = false
            guard let area else {
                showSetup()
                return
            }
            reader.start(area)
            showPlayer(beside: area)
        }
    }

    private func showPlayer(beside area: ReadingArea) {
        setContent(Player(reader: reader))
        let visible = area.screen.visibleFrame.insetBy(dx: 12, dy: 12)
        let width = panel.frame.width
        let right = area.frame.maxX + 14
        let left = area.frame.minX - width - 14
        let x = right + width <= visible.maxX ? right : (left >= visible.minX ? left : visible.maxX - width)
        let y = min(visible.maxY, max(visible.minY + panel.frame.height, area.frame.maxY))
        panel.setFrameTopLeftPoint(CGPoint(x: x, y: y))
        panel.level = .statusBar
        panel.orderFrontRegardless()
    }

    private func alert(_ message: String) {
        let prompt = NSAlert()
        prompt.messageText = "Reading stopped"
        prompt.informativeText = message
        prompt.beginSheetModal(for: panel)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !selecting { panel.makeKeyAndOrderFront(nil) }
        return true
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.terminate(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        reader.onStop = { _ in }
        if reader.running { reader.stop() }
    }
}
