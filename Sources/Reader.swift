import AVFoundation
import AppKit

@MainActor
final class Reader: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published private(set) var running = false
    @Published private(set) var paused = false
    @Published private(set) var progress = "Finding dialogue…"
    @Published private(set) var canReplay = false
    @Published private(set) var canSkip = false
    @Published var voiceID: String {
        didSet { UserDefaults.standard.set(voiceID, forKey: "voice") }
    }
    @Published var speed: Double {
        didSet { UserDefaults.standard.set(speed, forKey: "speed") }
    }
    let voices: [AVSpeechSynthesisVoice]
    var onStop: (Error?) -> Void = { _ in }

    private let speech = AVSpeechSynthesizer()
    private let capture = Capture()
    private let highlight = Highlight()
    private var connection: Task<Void, Never>?
    private var scan: Task<Void, Never>?
    private var history = ReadingHistory()
    private var visible: [Bubble] = []
    private var pending: [Bubble] = []
    private var imageSize = CGSize.zero
    private var utterance: AVSpeechUtterance?
    private var total = 0

    override init() {
        let defaults = UserDefaults.standard
        let installed = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.hasPrefix("en-") && $0.voiceTraits.isEmpty
        }.sorted { $0.name < $1.name }
        voices = installed
        let saved = installed.first { $0.identifier == defaults.string(forKey: "voice") }
        let premium = installed.first { $0.quality == .premium && $0.language == "en-US" }
        voiceID = (saved ?? premium ?? AVSpeechSynthesisVoice(language: "en-US"))?.identifier ?? ""
        speed = defaults.object(forKey: "speed") as? Double ?? 1
        super.init()
        speech.delegate = self
        capture.onChange = { [weak self] image in self?.changed(image) }
        capture.onError = { [weak self] error in self?.stop(error) }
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
        running = false
        onStop(error)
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
                let bubbles = try await Task.detached(priority: .userInitiated) {
                    let lines = try Dialogue.recognize(image)
                    return Page(image).ordered(Dialogue.group(lines))
                }.value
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
        if paused {
            speech.pauseSpeaking(at: .immediate)
        } else if utterance != nil {
            speech.continueSpeaking()
        } else {
            play()
        }
    }

    func replay() {
        silence()
        paused = false
        history = ReadingHistory()
        pending = visible
        total = pending.count
        play()
    }

    func next() {
        guard let current = pending.first else { return }
        history.finish(current)
        pending.removeFirst()
        silence()
        play()
    }

    private func silence() {
        utterance = nil
        speech.stopSpeaking(at: .immediate)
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
        let words = AVSpeechUtterance(string: current.text)
        words.voice = AVSpeechSynthesisVoice(identifier: voiceID) ?? AVSpeechSynthesisVoice(language: "en-US")
        words.rate = AVSpeechUtteranceDefaultSpeechRate * Float(speed)
        words.postUtteranceDelay = 0.24
        utterance = words
        canSkip = true
        highlight.mark(current, imageSize: imageSize)
        speech.speak(words)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            if let current = self.utterance, ObjectIdentifier(current) == id { next() }
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        willSpeakRangeOfSpeechString range: NSRange, utterance: AVSpeechUtterance
    ) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard let current = self.utterance, ObjectIdentifier(current) == id, let bubble = pending.first else {
                return
            }
            highlight.mark(bubble, at: range.location, imageSize: imageSize)
        }
    }
}
