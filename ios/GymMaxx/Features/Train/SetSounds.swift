import AVFoundation
import UIKit

/// The logged-set "tock", made to feel alive instead of looped: each log
/// picks one of a dozen near-identical takes (within about ±2.5% pitch, so
/// it never sounds like the same sample twice), and within an exercise each
/// set's tock sits one semitone above the last, so your ear hears the sets
/// climbing. The exercise's last set resolves up to the octave. A new
/// exercise starts from the bottom again.
///
/// Wraps `Feel` rather than changing it: the same success tap, the same
/// Sounds and Haptics settings, the same ambient audio session (so the
/// Silent switch mutes it and music keeps playing). Everything is
/// synthesised in memory from the tock's own two notes; there are no audio
/// files. It stays quiet for a moment around a record, so it never plays
/// over the award's clank.
@MainActor
enum SetSounds {
    /// Takes of the tock to pick from.
    static let variants = 12
    /// The climb stops here: nine semitones up is plenty for one exercise.
    static let maxStep = 9

    struct Take: Hashable {
        let step: Int
        let variant: Int
        let last: Bool
    }

    private static var players: [Take: AVAudioPlayer] = [:]
    private static var lastVariant = -1
    private static var quietUntil: Date = .distantPast
    private static var releaseTask: Task<Void, Never>?
    private static let notify = UINotificationFeedbackGenerator()

    /// A working set logged: the success tap, then the tock for the
    /// exercise's set `step` (0 for its first), resolving on its last set.
    static func setDone(step: Int, lastOfLift: Bool) {
        if Feel.hapticsOn, !Motion.uiTesting {
            notify.notificationOccurred(.success)
            notify.prepare()
        }
        // A set logged from the Lock Screen makes no sound: the app isn't in front.
        guard Feel.soundsOn, !Motion.uiTesting, Date.now >= quietUntil,
              UIApplication.shared.applicationState == .active else { return }
        play(Take(step: clamped(step), variant: nextVariant(), last: lastOfLift))
    }

    /// No tocks for a while: a record's award is about to land with its clank.
    static func hush(for seconds: Double) {
        quietUntil = max(quietUntil, Date.now.addingTimeInterval(seconds))
    }

    static func cancelWorkoutCues() {
        releaseTask?.cancel()
        releaseTask = nil
        for player in players.values where player.isPlaying { player.stop() }
    }

    // MARK: The notes

    static func clamped(_ step: Int) -> Int { min(max(0, step), maxStep) }

    /// How far a take sits from the plain tock: one semitone per set, times
    /// a small, even spread of detune across the takes.
    static func pitch(step: Int, variant: Int) -> Double {
        let semitones = Double(clamped(step))
        let v = min(max(0, variant), variants - 1)
        let spread = (Double(v) / Double(variants - 1) - 0.5) * 0.05
        return pow(2, semitones / 12) * (1 + spread)
    }

    /// The tock's two notes (a fifth apart, as `Synth` plays it), moved to
    /// the take's pitch; the last set adds the octave, so it lands.
    static func notes(_ take: Take) -> (length: Double, notes: [Synth.Note]) {
        let k = pitch(step: take.step, variant: take.variant)
        var out: [Synth.Note] = [
            Synth.Note(f: 660 * k, at: 0, dur: 0.07, gain: 0.7),
            Synth.Note(f: 990 * k, at: 0.07, dur: 0.09, gain: 0.6),
        ]
        guard take.last else { return (0.16, out) }
        out.append(Synth.Note(f: 1320 * k, at: 0.15, dur: 0.18, gain: 0.55, partials: [(1, 1), (2, 0.2)]))
        return (0.34, out)
    }

    /// A take never repeats the one before it.
    private static func nextVariant() -> Int {
        var v = Int.random(in: 0..<variants)
        if v == lastVariant { v = (v + 1) % variants }
        lastVariant = v
        return v
    }

    // MARK: Playing

    private static func play(_ take: Take) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, options: [.mixWithOthers])
        try? session.setActive(true)
        let made = notes(take)
        guard let player = players[take] ?? (try? AVAudioPlayer(data: wav(made.notes, length: made.length))) else { return }
        players[take] = player
        player.volume = 0.32
        player.currentTime = 0
        player.play()
        releaseTask?.cancel()
        let length = player.duration
        releaseTask = Task {
            try? await Task.sleep(for: .seconds(length + 0.2))
            guard !Task.isCancelled else { return }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    /// A 16-bit mono WAV of the notes, rendered the way `Synth` renders its
    /// cues: a 4 ms attack and an exponential fade on each note.
    static func wav(_ notes: [Synth.Note], length: Double) -> Data {
        let rate = 44_100.0
        let total = Int(rate * length)
        var buffer = [Double](repeating: 0, count: total)
        for n in notes {
            let start = Int(n.at * rate)
            let count = Int(n.dur * rate)
            for i in 0..<count where start + i < total {
                let t = Double(i) / rate
                let attack = min(1, Double(i) / (rate * 0.004))
                let env = attack * exp(-4.5 * t / n.dur)
                var v = 0.0
                for (ratio, amp) in n.partials { v += sin(2 * .pi * n.f * ratio * t) * amp }
                buffer[start + i] += v * env * n.gain
            }
        }
        let peak = max(0.0001, buffer.map { abs($0) }.max() ?? 1)
        let scale = min(1, 0.9 / peak)
        var data = Data()
        func put32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        func put16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        let bytes = total * 2
        data.append(contentsOf: Array("RIFF".utf8)); put32(UInt32(36 + bytes))
        data.append(contentsOf: Array("WAVEfmt ".utf8)); put32(16)
        put16(1); put16(1)
        put32(UInt32(rate)); put32(UInt32(rate * 2))
        put16(2); put16(16)
        data.append(contentsOf: Array("data".utf8)); put32(UInt32(bytes))
        for s in buffer { put16(UInt16(bitPattern: Int16(max(-1, min(1, s * scale)) * Double(Int16.max)))) }
        return data
    }
}
