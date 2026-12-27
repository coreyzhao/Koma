import AVFoundation
import SwiftUI

private let ink = Color(red: 0.12, green: 0.11, blue: 0.10)
private let paper = Color(red: 0.99, green: 0.98, blue: 0.95)
private let accent = Color(red: 0.79, green: 0.21, blue: 0.09)

struct Setup: View {
    @ObservedObject var reader: Reader
    let start: () -> Void
    let sample: () -> Void

    private static let comic = Bundle.main.url(forResource: "Moon", withExtension: "png").flatMap(
        NSImage.init(contentsOf:))

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .trailing) {
                Text("Koma")
                    .font(.custom("Georgia-Bold", size: 21))
                    .frame(maxWidth: .infinity)
                Button(action: sample) {
                    HStack(spacing: 3) {
                        Text("Sample")
                        Image(systemName: "arrow.up.right").font(.caption.bold())
                    }
                }
                .foregroundStyle(accent)
                .help("Open a sample manga page in your browser")
            }
            .frame(height: 48)

            if let comic = Self.comic {
                Image(nsImage: comic)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 316, height: 140, alignment: .top)
                    .clipped()
                    .overlay(Rectangle().strokeBorder(ink, lineWidth: 2))
                    .accessibilityHidden(true)
            }

            Text("Click Start and drag over the manga. Let Koma finish reading, then scroll down.")
                .font(.system(size: 14))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 15)

            Divider()
            HStack {
                Label("Voice", systemImage: "waveform")
                Spacer()
                Button(action: reader.preview) {
                    Image(systemName: reader.previewing ? "stop.circle.fill" : "play.circle.fill")
                        .font(.system(size: 19))
                        .foregroundStyle(accent)
                        .frame(width: 26, height: 28)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(reader.previewing ? "Stop preview" : "Preview voice")
                .help(reader.previewing ? "Stop preview" : "Preview voice")
                Picker("Voice", selection: $reader.voiceID) {
                    ForEach(Voice.allCases, id: \.rawValue) { voice in
                        Text(voice.name).tag(voice.rawValue)
                    }
                    Divider()
                    ForEach(reader.voices, id: \.identifier) { voice in
                        Text("\(voice.name) · \(voice.language.suffix(2))").tag(voice.identifier)
                    }
                }
                .labelsHidden()
                .fixedSize()
                .pickerStyle(.menu)
                .buttonStyle(.borderless)
                .accessibilityLabel("Reading voice")
            }
            .frame(height: 38)
            Divider()
            HStack {
                Label("Speed", systemImage: "speedometer")
                Spacer()
                Slider(value: $reader.speed, in: 0.6...1.4, step: 0.1) {
                    Text("Reading speed")
                }
                .labelsHidden()
                .tint(accent)
                .frame(width: 132)
                Text(String(format: "%.1f×", reader.speed))
                    .monospacedDigit()
                    .frame(width: 40, alignment: .trailing)
            }
            .frame(height: 38)

            Button(action: start) {
                Label("Start reading", systemImage: "viewfinder")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .foregroundStyle(.white)
                    .background(accent, in: RoundedRectangle(cornerRadius: 11))
                    .contentShape(Rectangle())
            }
            .keyboardShortcut(.return, modifiers: [])
            .padding(.top, 10)
        }
        .padding(.horizontal, 19)
        .padding(.bottom, 18)
        .frame(width: 354)
        .buttonStyle(.plain)
        .foregroundStyle(ink)
        .background(paper)
        .environment(\.colorScheme, .light)
        .ignoresSafeArea()
    }
}

struct Player: View {
    @ObservedObject var reader: Reader

    var body: some View {
        VStack(spacing: 4) {
            Text(reader.paused ? "Paused" : reader.progress)
                .font(.system(size: 13, weight: .medium))
                .frame(height: 30)
                .padding(.horizontal, 24)
            HStack(spacing: 10) {
                control("arrow.counterclockwise", "Replay visible dialogue", reader.replay)
                    .disabled(!reader.canReplay)
                control(
                    reader.paused ? "play.fill" : "pause.fill",
                    reader.paused ? "Resume" : "Pause", reader.togglePause)
                control("forward.end.fill", "Next bubble", reader.next)
                    .disabled(!reader.canSkip || reader.paused)
                Button {
                    reader.stop()
                } label: {
                    Label("Stop", systemImage: "stop.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 76, height: 32)
                        .background(accent, in: Capsule())
                        .contentShape(Capsule())
                }
            }
            .padding(.horizontal, 14)
        }
        .padding(.bottom, 13)
        .buttonStyle(.plain)
        .foregroundStyle(ink)
        .background(paper)
        .environment(\.colorScheme, .light)
        .ignoresSafeArea()
    }

    private func control(_ icon: String, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .help(name)
        .accessibilityLabel(name)
    }
}
