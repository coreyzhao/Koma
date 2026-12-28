import AVFoundation
import AppKit

@MainActor
final class Reader: NSObject, ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var paused = false
    @Published private(set) var progress = "Finding dialogue…"
    @Published private(set) var canReplay = false
    @Published private(set) var canSkip = false
    @Published private(set) var previewing = false
    @Published var voiceID: String {
        didSet {
            stopPreview()
            UserDefaults.standard.set(voiceID, forKey: "voice")
        }
    }
    @Published var speed: Double {
        didSet { UserDefaults.standard.set(speed, forKey: "speed") }
    }
    let voices: [AVSpeechSynthesisVoice]
    var onStop: (Error?) -> Void = { _ in }

    private let narrator = Narrator()
    private let capture = Capture()
    private let highlight = Highlight()
    private var connection: Task<Void, Never>?
    private var scan: Task<Void, Never>?
    private var history = ReadingHistory()
    private var visible: [Bubble] = []
    private var pending: [Bubble] = []
    private var imageSize = CGSize.zero
    private var total = 0

    override init() {
        let defaults = UserDefaults.standard
        let installed = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.hasPrefix("en-") && $0.voiceTraits.isEmpty
        }.sorted { $0.name < $1.name }
        voices = installed
        let saved = defaults.string(forKey: "voice")
        if let saved, Voice(rawValue: saved) != nil || installed.contains(where: { $0.identifier == saved }) {
            voiceID = saved
        } else {
            voiceID = Voice.heart.rawValue
        }
        speed = defaults.object(forKey: "speed") as? Double ?? 1
        super.init()
        narrator.onLine = { [weak self] location in
            guard let self, let bubble = pending.first else { return }
            highlight.mark(bubble, at: location, imageSize: imageSize)
        }
        narrator.onFinish = { [weak self] in
            guard let self else { return }
            if previewing { stopPreview() } else { next() }
        }
        capture.onChange = { [weak self] image in self?.changed(image) }
        capture.onError = { [weak self] error in self?.stop(error) }
    }

    func preview() {
        if previewing {
            stopPreview()
            return
        }
        previewing = true
        let sample = Line(text: "Hey, wait up! Did that cat just talk?", box: .zero)
        narrator.speak(Bubble([sample]), voiceID: voiceID, speed: speed)
    }

    func stopPreview() {
        guard previewing else { return }
        previewing = false
        narrator.stop()
    }

    func start(_ area: ReadingArea) {
        running = true
        progress = "Finding dialogue…"
        highlight.show(in: area)
        connection = Task {
            do {
                try await capture.start(area)
                try await Task.sleep(for: .seconds(5))
                if scan == nil { stop(CaptureError.missingImage) }
            } catch {
                if !Task.isCancelled { stop(error) }
            }
        }
    }

    func stop(_ error: Error? = nil) {
        connection?.cancel()
        scan?.cancel()
        scan = nil
        capture.stop()
        silence()
        highlight.hide()
        visible = []
        pending = []
        history = ReadingHistory()
        canReplay = false
        paused = false
        narrator.setPaused(false)
        running = false
        onStop(error)
    }

    @concurrent private static func readPage(_ image: CGImage) async throws -> [Bubble] {
        let lines = try Dialogue.recognize(image)
        try Task.checkCancellation()
        return Page(image).ordered(Dialogue.group(lines))
    }

    private func changed(_ image: CGImage) {
        scan?.cancel()
        silence()
        canReplay = false
        pending = []
        progress = "Finding dialogue…"
        imageSize = CGSize(width: image.width, height: image.height)
        scan = Task {
            do {
                try await Task.sleep(for: .milliseconds(450))
                let bubbles = try await Self.readPage(image)
                try Task.checkCancellation()
                visible = bubbles
                canReplay = !bubbles.isEmpty
                pending = history.unread(bubbles)
                total = pending.count
                play()
            } catch {
                if !Task.isCancelled { stop(error) }
            }
        }
    }

    func togglePause() {
        paused.toggle()
        narrator.setPaused(paused)
        if !paused && !canSkip { play() }
    }

    func replay() {
        silence()
        paused = false
        narrator.setPaused(false)
        history = ReadingHistory()
        pending = visible
        total = pending.count
        play()
    }

    func next() {
        guard let current = pending.first else { return }
        history.finish(current)
        pending.removeFirst()
        silence(keepNext: true)
        play()
    }

    private func silence(keepNext: Bool = false) {
        narrator.stop(keepNext: keepNext)
        highlight.mark(nil)
        canSkip = false
    }

    private func play() {
        guard !paused else { return }
        guard let current = pending.first else {
            progress = visible.isEmpty ? "No dialogue in view" : "Scroll for more"
            return
        }
        progress = "Reading \(total - pending.count + 1) of \(total)"
        canSkip = true
        highlight.mark(current, imageSize: imageSize)
        narrator.speak(current, following: pending.dropFirst().first, voiceID: voiceID, speed: speed)
    }
}
