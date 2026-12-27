import AVFoundation

enum Voice: String, CaseIterable {
    case heart = "af_heart"
    case bella = "af_bella"
    case michael = "am_michael"
    case emma = "bf_emma"

    var name: String {
        switch self {
        case .heart: "Heart · US"
        case .bella: "Bella · US"
        case .michael: "Michael · US"
        case .emma: "Emma · UK"
        }
    }
}

struct Clip {
    let audio: Data
    let starts: [Double]
}

actor Kokoro {
    private lazy var session = Bundle.main.resourceURL.flatMap {
        VoiceSession(folder: $0.appending(path: "Voice"))
    }

    func render(_ bubble: Bubble, voice: Voice, speed: Double) -> Clip? {
        guard !Task.isCancelled, bubble.text.count <= 500 else { return nil }
        let starts = NSMutableArray()
        let text = bubble.text
        let lines = zip(bubble.lineStarts, bubble.lineStarts.dropFirst() + [text.utf16.count]).map { start, end in
            (text as NSString).substring(with: NSRange(location: start, length: end - start))
                .trimmingCharacters(in: .whitespaces)
        }
        let phrases = text == text.uppercased() ? lines.map { $0.lowercased() } : lines
        guard let audio = session?.render(phrases, voice: voice.rawValue, speed: Float(speed), starts: starts),
            let timing = starts as? [Double], timing.count == lines.count
        else { return nil }
        return Clip(audio: audio, starts: timing)
    }
}

@MainActor
final class Narrator: NSObject, AVSpeechSynthesizerDelegate {
    var onFinish: () -> Void = {}
    var onLine: (Int) -> Void = { _ in }

    private let fallbackVoice = "com.apple.voice.premium.en-US.Ava"
    private let model = Kokoro()
    private let system = AVSpeechSynthesizer()
    private var utterance: AVSpeechUtterance?
    private var player: AVAudioPlayer?
    private var playback: Task<Void, Never>?
    private var prepared: Task<Clip?, Never>?
    private var paused = false

    override init() {
        super.init()
        system.delegate = self
    }

    func speak(_ bubble: Bubble, following: Bubble? = nil, voiceID: String, speed: Double) {
        guard let voice = Voice(rawValue: voiceID) else {
            speakSystem(bubble.text, voiceID: voiceID, speed: speed)
            return
        }
        let current = prepared
        prepared = nil
        playback = Task {
            let clip: Clip?
            if let current {
                clip = await current.value
            } else {
                clip = await model.render(bubble, voice: voice, speed: speed)
            }
            guard !Task.isCancelled else { return }
            guard let clip, let audio = try? AVAudioPlayer(data: clip.audio), audio.prepareToPlay() else {
                speakSystem(bubble.text, voiceID: fallbackVoice, speed: speed)
                return
            }
            player = audio
            audio.currentTime = max(0, clip.starts[0] - 0.12)
            if !paused && !audio.play() {
                player = nil
                speakSystem(bubble.text, voiceID: fallbackVoice, speed: speed)
                return
            }
            if let following {
                prepared = Task { await model.render(following, voice: voice, speed: speed) }
            }
            var line = 0
            while !Task.isCancelled && (paused || audio.isPlaying) {
                if line + 1 < clip.starts.count && audio.currentTime >= clip.starts[line + 1] {
                    line += 1
                    onLine(bubble.lineStarts[line])
                }
                try? await Task.sleep(for: .milliseconds(30))
            }
            if !Task.isCancelled {
                player = nil
                onFinish()
            }
        }
    }

    private func speakSystem(_ text: String, voiceID: String, speed: Double) {
        let words = AVSpeechUtterance(string: text)
        words.voice = AVSpeechSynthesisVoice(identifier: voiceID) ?? AVSpeechSynthesisVoice(language: "en-US")
        words.rate = AVSpeechUtteranceDefaultSpeechRate * Float(speed)
        words.postUtteranceDelay = 0.24
        utterance = words
        system.speak(words)
        if paused { system.pauseSpeaking(at: .immediate) }
    }

    func setPaused(_ pause: Bool) {
        paused = pause
        if pause {
            player?.pause()
            system.pauseSpeaking(at: .immediate)
        } else {
            player?.play()
            system.continueSpeaking()
        }
    }

    func stop(keepNext: Bool = false) {
        playback?.cancel()
        playback = nil
        if !keepNext {
            prepared?.cancel()
            prepared = nil
        }
        player?.stop()
        player = nil
        utterance = nil
        system.stopSpeaking(at: .immediate)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            if let current = self.utterance, ObjectIdentifier(current) == id { onFinish() }
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        willSpeakRangeOfSpeechString range: NSRange, utterance: AVSpeechUtterance
    ) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            if let current = self.utterance, ObjectIdentifier(current) == id { onLine(range.location) }
        }
    }
}
