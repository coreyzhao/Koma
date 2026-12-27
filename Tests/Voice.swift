import AVFoundation
import Foundation

let folder = URL(fileURLWithPath: ".build/Runtime/Voice")
let session = VoiceSession(folder: folder)!

@MainActor func duration(_ voice: String, speed: Float = 1) throws -> TimeInterval {
    let starts = NSMutableArray()
    let lines = ["hey,", "wait up!", "did that cat", "just talk?"]
    let data = session.render(lines, voice: voice, speed: speed, starts: starts)!
    let player = try AVAudioPlayer(data: data)
    let times = starts as! [Double]
    precondition(times.count == lines.count && times.sorted() == times)
    precondition(times.last! < player.duration && player.duration > 1)
    precondition(data.dropFirst(44).contains(where: { $0 != 0 }))
    return player.duration
}

let normal = try duration("af_heart")
let fast = try duration("af_heart", speed: 1.3)
precondition(fast < normal)
for voice in ["af_bella", "am_michael", "bf_emma"] {
    _ = try duration(voice)
}
print("Rendered all four voices with line timings and adjustable speed")
