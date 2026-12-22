import AVFoundation
import CoreHaptics
import UIKit

/// What you feel and hear at the moments that matter
/// (haptics-and-sound.md). One haptic per action, a heavier feel for a
/// bigger moment, sounds that mix with your music and follow the Silent
/// switch. Only the rest timer ending and a record fire without a tap.
@MainActor
enum Feel {
    // MARK: Settings

    enum RestSound: String, CaseIterable, Identifiable {
        case bell, clank, whistle, chime, vibrate
        var id: String { rawValue }
        var title: String {
            switch self {
            case .bell: "Bell"
            case .clank: "Plate clank"
            case .whistle: "Whistle"
            case .chime: "Chime"
            case .vibrate: "Vibrate only"
            }
        }
    }

    static let soundsKey = "feel.sounds"
    static let hapticsKey = "feel.haptics"
    static let restSoundKey = "feel.restSound"
    static let restVolumeKey = "feel.restVolume"
    /// Opt-in: rings through Silent and Focus (AlarmKit when away,
    /// the playback session when open).
    static let alarmKey = "feel.alarmRest"

    private static var defaults: UserDefaults { .standard }
    static var soundsOn: Bool { defaults.object(forKey: soundsKey) as? Bool ?? true }
    static var hapticsOn: Bool { defaults.object(forKey: hapticsKey) as? Bool ?? true }
    static var restSound: RestSound { RestSound(rawValue: defaults.string(forKey: restSoundKey) ?? "") ?? .bell }
    /// 0 low, 1 normal, 2 high.
    static var restVolume: Int { defaults.object(forKey: restVolumeKey) as? Int ?? 1 }
    static var alarmStyle: Bool { defaults.bool(forKey: alarmKey) }

    // MARK: Moments

    /// Number pad digit: the most frequent haptic, so barely there.
    static func key() { impact(.rigid, 0.45) }
    static func backspace() { impact(.soft, 0.4) }
    /// ±1 step; a firmer tick only when passing last session's number.
    static func step(passedLast: Bool) {
        guard hapticsOn else { return }
        if passedLast { impact(.medium, 0.8) } else { selectionGenerator.selectionChanged() }
    }
    static func entered() { impact(.medium, 0.7) }
    /// Picking one of a few: a suggestion, the next lift, ±15 s of rest.
    static func selection() {
        guard hapticsOn, !Motion.uiTesting else { return }
        selectionGenerator.selectionChanged()
        selectionGenerator.prepare()
    }
    /// A warm-up ticked: soft, so success stays for real sets.
    static func warmupDone() { impact(.soft, 0.5) }
    /// A supplement ticked on Health: impact.light.
    static func supplementTaken() { impact(.light, 1) }
    /// Skipping rest: a soft tap, so it doesn't sound like the bell.
    static func skip() { impact(.soft, 0.5) }

    /// A rolling total lands: one soft tick, never per digit.
    static func rollTick() { impact(.soft, 0.4) }

    /// The splash: one heavy hit as the B lands.
    static func slam() { impact(.heavy, 1) }

    /// Pull to refresh armed: the walker reaches the finish tick. Soft, so
    /// a pull feels like a nudge, not a hit.
    static func refreshArmed() { impact(.soft, 0.9) }

    /// Equipment's mechanical clunk: one rigid tap at `intensity` (a plate
    /// on the bar, a dumbbell picked). Follows the Haptics setting.
    static func clunk(_ intensity: CGFloat) { impact(.rigid, intensity) }

    /// A plate going on, heavier for a heavier plate.
    static func plateOn(_ plate: Double) {
        let intensity: CGFloat = plate >= 45 ? 1 : plate >= 25 ? 0.8 : plate >= 10 ? 0.6 : plate >= 5 ? 0.45 : 0.35
        impact(.heavy, intensity)
        playTone(.clank, gain: 0.25 + 0.3 * Float(intensity))
    }

    /// A working set logged.
    static func setDone() {
        if hapticsOn { notify.notificationOccurred(.success) }
        playTone(.tock, gain: 0.32)
    }

    /// The biggest moment: pattern A, peaking at 0.48 s on the gold turn.
    static func record() {
        playPattern(Patterns.record)
        playTone(.rise, gain: 1)
    }

    /// Workout saved: pattern B on the summary.
    static func finished() {
        playPattern(Patterns.finish)
        playTone(.chord, gain: 0.8)
    }

    /// A small thing worked: a short session saved, text copied, a card
    /// saved to Photos. One plain success tap, no sound.
    static func success() {
        guard hapticsOn, !Motion.uiTesting else { return }
        notify.notificationOccurred(.success)
    }

    static func streak() {
        if hapticsOn { impact(.medium, 0.9) }
        playTone(.sparkle, gain: 0.4)
    }

    static func error() {
        if hapticsOn { notify.notificationOccurred(.error) }
        playTone(.thud, gain: 0.16)
    }

    /// Rest is nearly over: a light tap at 10 s, then Up's rising 3-2-1
    /// (motion spec S2: T .35, .45, .55 at sharpness .8), one a second.
    static func restTick(_ secondsLeft: Int) {
        guard UIApplication.shared.applicationState == .active else { return }
        if secondsLeft >= 10 { impact(.light, 0.5); return }
        switch secondsLeft {
        case 3: play(.up3, gym: gymMode)
        case 2: play(.up2, gym: gymMode)
        default: play(.up1, gym: gymMode)
        }
    }

    /// Rest over with the app open: Up's two knocks (unless Rest-over
    /// knocks is off) and the chosen sound. Mixes with music; plays through
    /// Silent only with the Alarm-style timer on.
    static func restEnd() {
        if restKnocks { play(.knocks, gym: gymMode) }
        let sound = restSound
        guard sound != .vibrate else { return }
        let gain: Float = [0.4, 0.7, 1.0][min(2, max(0, restVolume))]
        playTone(Tone(rest: sound), gain: gain, throughSilent: alarmStyle)
    }

    /// Plays the rest sound from Settings so you hear what you picked.
    static func preview(_ sound: RestSound) {
        if sound == .vibrate { play(.knocks); return }
        let gain: Float = [0.4, 0.7, 1.0][min(2, max(0, restVolume))]
        playTone(Tone(rest: sound), gain: gain, force: true)
    }

    // MARK: Haptics

    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let notify = UINotificationFeedbackGenerator()
    private static var impacts: [UIImpactFeedbackGenerator.FeedbackStyle: UIImpactFeedbackGenerator] = [:]

    private static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle, _ intensity: CGFloat) {
        guard hapticsOn, !Motion.uiTesting else { return }
        let g = impacts[style] ?? UIImpactFeedbackGenerator(style: style)
        impacts[style] = g
        g.impactOccurred(intensity: intensity)
        g.prepare()
    }

    /// Readies the generators the logger is about to use.
    static func prepareLogger() {
        guard hapticsOn, !Motion.uiTesting else { return }
        for s in [UIImpactFeedbackGenerator.FeedbackStyle.rigid, .soft, .medium] {
            let g = impacts[s] ?? UIImpactFeedbackGenerator(style: s)
            impacts[s] = g
            g.prepare()
        }
        notify.prepare()
        _ = engine
    }

    private static var engine: CHHapticEngine? = {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return nil }
        let e = try? CHHapticEngine()
        e?.playsHapticsOnly = true
        e?.isAutoShutdownEnabled = true
        return e
    }()

    private static func pattern(_ events: [CHHapticEvent], curves: [CHHapticParameterCurve] = []) {
        guard hapticsOn, !Motion.uiTesting else { return }
        guard let engine else {
            notify.notificationOccurred(.success)
            return
        }
        do {
            try engine.start()
            let p = try CHHapticPattern(events: events, parameterCurves: curves)
            try engine.makePlayer(with: p).start(atTime: CHHapticTimeImmediate)
        } catch {
            notify.notificationOccurred(.success)
        }
    }

    private static func playPattern(_ p: (events: [CHHapticEvent], curves: [CHHapticParameterCurve])) {
        pattern(p.events, curves: p.curves)
    }

    enum Patterns {
        static func tap(_ t: TimeInterval, _ i: Float, _ s: Float) -> CHHapticEvent {
            CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: i),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: s)], relativeTime: t)
        }
        static func hum(_ t: TimeInterval, _ d: TimeInterval, _ i: Float, _ s: Float, decay: Float? = nil) -> CHHapticEvent {
            var p = [CHHapticEventParameter(parameterID: .hapticIntensity, value: i),
                     CHHapticEventParameter(parameterID: .hapticSharpness, value: s)]
            if let decay {
                p.append(CHHapticEventParameter(parameterID: .sustained, value: 0))
                p.append(CHHapticEventParameter(parameterID: .decayTime, value: decay))
            }
            return CHHapticEvent(eventType: .hapticContinuous, parameters: p, relativeTime: t, duration: d)
        }
        static func curve(_ t: TimeInterval, _ points: [(TimeInterval, Float)]) -> CHHapticParameterCurve {
            CHHapticParameterCurve(parameterID: .hapticIntensityControl,
                                   controlPoints: points.map { .init(relativeTime: $0.0, value: $0.1) }, relativeTime: t)
        }

        /// Pattern A: three building ticks, a swell, the hit, a shimmer. 0.82 s.
        static var record: (events: [CHHapticEvent], curves: [CHHapticParameterCurve]) {
            ([tap(0, 0.5, 0.6), tap(0.08, 0.65, 0.65), tap(0.16, 0.8, 0.7),
              hum(0.24, 0.22, 1, 0.3),
              tap(0.48, 1, 1),
              hum(0.52, 0.30, 0.6, 0.2, decay: 0.3)],
             [curve(0.24, [(0, 0.4), (0.22, 1)])])
        }

        /// Pattern B: three rising stamps, a fading rumble, a crisp seal. 1.2 s.
        static var finish: (events: [CHHapticEvent], curves: [CHHapticParameterCurve]) {
            ([tap(0, 0.7, 0.4), tap(0.15, 0.85, 0.5), tap(0.30, 1, 0.6),
              hum(0.30, 0.5, 0.5, 0.1),
              tap(0.90, 0.6, 0.9)],
             [curve(0.30, [(0, 1), (0.5, 0)])])
        }

        /// Rest over: three sharp taps 0.15 s apart.
        static var restEnd: (events: [CHHapticEvent], curves: [CHHapticParameterCurve]) {
            ([tap(0, 1, 0.8), tap(0.15, 1, 0.8), tap(0.30, 1, 0.8)], [])
        }
    }

    // MARK: Sound

    enum Tone: String, CaseIterable {
        case tock, rise, chord, sparkle, pip, thud, bell, clank, whistle, chime, silent
        /// The medal's catch (Record clink) and a bar racked (Finish sound).
        case clink, rack
        init(rest: RestSound) {
            switch rest {
            case .bell: self = .bell
            case .clank: self = .clank
            case .whistle: self = .whistle
            case .chime: self = .chime
            case .vibrate: self = .silent
            }
        }
    }

    private static var players: [Tone: AVAudioPlayer] = [:]
    private static var cueTask: Task<Void, Never>?

    /// Mixes with music in the ambient session, so Silent mutes it and
    /// Spotify keeps playing. `throughSilent` ducks the music for the cue
    /// and hands it back afterwards.
    private static func playTone(_ tone: Tone, gain: Float, throughSilent: Bool = false, force: Bool = false) {
        guard soundsOn || force, !Motion.uiTesting, tone != .silent else { return }
        let session = AVAudioSession.sharedInstance()
        if throughSilent {
            try? session.setCategory(.playback, options: [.mixWithOthers, .duckOthers])
        } else {
            try? session.setCategory(.ambient, options: [.mixWithOthers])
        }
        try? session.setActive(true)
        guard let player = players[tone] ?? (try? AVAudioPlayer(data: Synth.wav(tone))) else { return }
        players[tone] = player
        player.volume = gain
        player.currentTime = 0
        player.play()
        cueTask?.cancel()
        let length = player.duration
        cueTask = Task {
            try? await Task.sleep(for: .seconds(length + 0.2))
            guard !Task.isCancelled else { return }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    /// Stop sounds and any remaining taps in a scheduled pattern. A
    /// transient that has already reached the haptic motor cannot be recalled.
    static func cancelWorkoutCues() {
        cueTask?.cancel()
        cueTask = nil
        for player in players.values where player.isPlaying { player.stop() }
        engine?.stop(completionHandler: nil)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Writes the rest sounds to Library/Sounds so a notification can play
    /// them while the app is closed. Returns the file name for the pick.
    @discardableResult
    static func installNotificationSounds() -> String {
        let fm = FileManager.default
        guard let lib = fm.urls(for: .libraryDirectory, in: .userDomainMask).first else { return "" }
        let dir = lib.appendingPathComponent("Sounds", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        for sound in RestSound.allCases {
            let url = dir.appendingPathComponent(notificationFile(sound))
            if !fm.fileExists(atPath: url.path) {
                try? Synth.wav(Tone(rest: sound), notification: true).write(to: url)
            }
        }
        return notificationFile(restSound)
    }

    static func notificationFile(_ s: RestSound) -> String { "bruut_rest_\(s.rawValue).wav" }
}

// MARK: - Named haptics

/// The motion spec's haptics (mockups/app-v1/motion-spec.txt, section 3):
/// one name per pattern. Haptics off plays nothing; Celebrations off plays
/// Medal, Streak and Full as Set (the app has no Celebrations setting yet,
/// so callers pass it on); Low Power Mode plays only a pattern's strongest
/// event; gym mode (a workout running) lifts every intensity by a fifth,
/// capped at 1. A pattern that answers the person's own tap always plays;
/// one that arrives on its own is dropped within 2 s of the last.
extension Feel {
    enum Haptic: String, CaseIterable, Sendable {
        case tick, set, start, lock, medal, done, nope, lands, raise, full, streak, lift, seat
        /// Up (motion spec S2): the rest's 3-2-1, one event a second, then
        /// the two knocks at its end. Split so +15 or Skip simply stops it.
        case up3, up2, up1, knocks

        /// Transient events as (ms, intensity, sharpness); empty for the
        /// system feedback (Tick, Done, Nope).
        var events: [(ms: Double, intensity: Float, sharpness: Float)] {
            switch self {
            case .tick, .done, .nope: return []
            case .set: return [(0, 0.60, 0.60)]
            case .start: return [(0, 0.70, 0.50)]
            case .lock: return [(0, 0.70, 1.00)]
            case .medal: return [(0, 1.00, 0.25), (80, 0.35, 0.15)]
            case .lands: return [(0, 0.50, 0.35)]
            case .raise: return [(0, 0.45, 0.55)]
            case .full: return [(0, 0.70, 0.40)]
            case .streak: return [(0, 0.90, 0.30)]
            case .lift: return [(0, 0.55, 0.50)]
            case .seat: return [(0, 0.45, 0.40)]
            case .up3: return [(0, 0.35, 0.80)]
            case .up2: return [(0, 0.45, 0.80)]
            case .up1: return [(0, 0.55, 0.80)]
            case .knocks: return [(0, 0.95, 0.45), (110, 0.60, 0.45)]
            }
        }

        /// Plays as Set with Celebrations off.
        var celebration: Bool { self == .medal || self == .streak || self == .full }
    }

    /// When the last custom pattern played, for the 2 s rule.
    private static var lastCustom: Date?
    static let quietWindow: TimeInterval = 2

    /// The events a pattern plays after the rules (Low Power, gym mode),
    /// or nil when the 2 s rule drops it. Kept apart from the motor so the
    /// rules can be tested.
    static func events(_ haptic: Haptic, ownTap: Bool, gym: Bool, celebrations: Bool, lowPower: Bool,
                       now: Date, last: Date?) -> [(ms: Double, intensity: Float, sharpness: Float)]? {
        let name = !celebrations && haptic.celebration ? Haptic.set : haptic
        if !ownTap, let last, now.timeIntervalSince(last) < quietWindow { return nil }
        var list = name.events
        if lowPower, let strongest = list.max(by: { $0.intensity < $1.intensity }) {
            list = [(ms: 0, intensity: strongest.intensity, sharpness: strongest.sharpness)]
        }
        let gain: Float = gym ? 1.2 : 1
        return list.map { (ms: $0.ms, intensity: min(1, $0.intensity * gain), sharpness: $0.sharpness) }
    }

    /// Plays a named pattern.
    /// - Parameters:
    ///   - ownTap: it answers the person's own tap, so it always plays.
    ///   - gym: a workout is running.
    static func play(_ haptic: Haptic, ownTap: Bool = true, gym: Bool = false, celebrations: Bool = true) {
        guard hapticsOn, !Motion.uiTesting else { return }
        switch haptic {
        case .tick:
            selectionGenerator.selectionChanged()
            selectionGenerator.prepare()
            return
        case .done:
            notify.notificationOccurred(.success)
            return
        case .nope:
            notify.notificationOccurred(.error)
            return
        default:
            break
        }
        let now = Date()
        guard let list = events(haptic, ownTap: ownTap, gym: gym, celebrations: celebrations,
                                lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled, now: now, last: lastCustom),
              !list.isEmpty else { return }
        lastCustom = now
        pattern(list.map { Patterns.tap($0.ms / 1000, $0.intensity, $0.sharpness) })
    }
}

/// Bruut's sounds, built in memory so there are no audio files to license.
enum Synth {
    struct Note { let f: Double; let at: Double; let dur: Double; let gain: Double; var partials: [(Double, Double)] = [(1, 1)]; var noise = 0.0 }

    static func notes(_ tone: Feel.Tone) -> (length: Double, notes: [Note]) {
        let bellPartials: [(Double, Double)] = [(1, 1), (2.76, 0.45), (5.4, 0.2), (8.9, 0.08)]
        switch tone {
        case .tock:
            return (0.16, [Note(f: 660, at: 0, dur: 0.07, gain: 0.7), Note(f: 990, at: 0.07, dur: 0.09, gain: 0.6)])
        case .rise:
            let shimmer: [(Double, Double)] = [(1, 1), (2, 0.35), (3, 0.18), (4.2, 0.1)]
            return (0.9, [Note(f: 523.25, at: 0, dur: 0.22, gain: 0.55, partials: shimmer),
                          Note(f: 659.25, at: 0.16, dur: 0.24, gain: 0.6, partials: shimmer),
                          Note(f: 783.99, at: 0.32, dur: 0.28, gain: 0.7, partials: shimmer),
                          Note(f: 1046.5, at: 0.48, dur: 0.42, gain: 0.9, partials: shimmer),
                          Note(f: 2093, at: 0.5, dur: 0.38, gain: 0.25, partials: bellPartials)])
        case .chord:
            return (1.15, [Note(f: 261.63, at: 0, dur: 1.1, gain: 0.45, partials: [(1, 1), (2, 0.3)]),
                           Note(f: 329.63, at: 0.15, dur: 0.95, gain: 0.4, partials: [(1, 1), (2, 0.3)]),
                           Note(f: 392, at: 0.3, dur: 0.8, gain: 0.4, partials: [(1, 1), (2, 0.3)]),
                           Note(f: 523.25, at: 0.3, dur: 0.8, gain: 0.35, partials: [(1, 1), (2, 0.25)]),
                           Note(f: 1046.5, at: 0.9, dur: 0.25, gain: 0.25, partials: bellPartials)])
        case .sparkle:
            return (0.32, [1568.0, 1975.5, 2349.3].enumerated().map { i, f in Note(f: f, at: Double(i) * 0.07, dur: 0.18, gain: 0.4, partials: bellPartials) })
        case .pip:
            return (0.07, [Note(f: 1000, at: 0, dur: 0.06, gain: 0.6)])
        case .thud:
            return (0.13, [Note(f: 120, at: 0, dur: 0.12, gain: 0.9, partials: [(1, 1), (2, 0.2)])])
        case .bell:
            return (0.65, [Note(f: 880, at: 0, dur: 0.6, gain: 0.8, partials: bellPartials)])
        case .clank:
            return (0.14, [Note(f: 340, at: 0, dur: 0.12, gain: 0.7, partials: [(1, 1), (2.32, 0.6), (3.87, 0.4), (6.1, 0.25)], noise: 0.25)])
        case .whistle:
            return (0.5, [Note(f: 2100, at: 0, dur: 0.16, gain: 0.5, noise: 0.06), Note(f: 2300, at: 0.24, dur: 0.24, gain: 0.5, noise: 0.06)])
        case .chime:
            return (0.75, [Note(f: 1318.5, at: 0, dur: 0.35, gain: 0.5, partials: bellPartials),
                           Note(f: 1046.5, at: 0.18, dur: 0.35, gain: 0.5, partials: bellPartials),
                           Note(f: 783.99, at: 0.36, dur: 0.38, gain: 0.55, partials: bellPartials)])
        case .silent:
            return (0.3, [])
        case .clink:
            return (0.3, [Note(f: 2637, at: 0, dur: 0.26, gain: 0.5, partials: bellPartials)])
        case .rack:
            return (0.32, [Note(f: 98, at: 0, dur: 0.18, gain: 0.9, partials: [(1, 1), (2.4, 0.5), (4.1, 0.3)], noise: 0.3),
                           Note(f: 220, at: 0.12, dur: 0.18, gain: 0.5, partials: [(1, 1), (2.32, 0.6), (3.87, 0.4)], noise: 0.2)])
        }
    }

    /// A 16-bit mono WAV. Notification copies repeat the cue to about 1.2 s.
    static func wav(_ tone: Feel.Tone, notification: Bool = false) -> Data {
        let rate = 44_100.0
        let (length, parts) = Self.notes(tone)
        let repeats = notification && tone != .silent ? max(1, Int((1.2 / length).rounded())) : 1
        let total = Int(rate * length) * repeats
        var buffer = [Double](repeating: 0, count: total)
        var seed: UInt64 = 0x2545F4914F6CDD1D
        for r in 0..<repeats {
            for n in parts {
                let start = Int((n.at + Double(r) * length) * rate)
                let count = Int(n.dur * rate)
                for i in 0..<count where start + i < total {
                    let t = Double(i) / rate
                    let attack = min(1, Double(i) / (rate * 0.004))
                    let env = attack * exp(-4.5 * t / n.dur)
                    var v = 0.0
                    for (ratio, amp) in n.partials { v += sin(2 * .pi * n.f * ratio * t) * amp }
                    if n.noise > 0 {
                        seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
                        v += (Double(seed % 2000) / 1000 - 1) * n.noise
                    }
                    buffer[start + i] += v * env * n.gain
                }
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

// MARK: - The logger's moments

/// The logger's named moments (motion spec S1, S4, S5, S8) and the
/// switches behind them. The switches live under Settings › Sounds and
/// haptics; until that page shows one, its default applies.
extension Feel {
    /// While a workout runs every custom intensity is lifted by a fifth.
    static let gymModeKey = "feel.gymMode"
    /// Off: Medal, Streak and Full play as Set and the medal hangs still.
    static let celebrationsKey = "feel.celebrations"
    /// Up's two knocks at the end of rest.
    static let restKnocksKey = "feel.restKnocks"
    /// A small clink as the record's medal catches.
    static let recordClinkKey = "feel.recordClink"
    /// A bar racked as the workout is finished.
    static let finishSoundKey = "feel.finishSound"

    static var gymMode: Bool { UserDefaults.standard.object(forKey: gymModeKey) as? Bool ?? true }
    static var celebrations: Bool { UserDefaults.standard.object(forKey: celebrationsKey) as? Bool ?? true }
    static var restKnocks: Bool { UserDefaults.standard.object(forKey: restKnocksKey) as? Bool ?? true }
    static var recordClink: Bool { UserDefaults.standard.object(forKey: recordClinkKey) as? Bool ?? false }
    static var finishSound: Bool { UserDefaults.standard.object(forKey: finishSoundKey) as? Bool ?? false }

    /// A working set ticked: Set, and on a record the medal's own beats as
    /// it lands in the row (one pattern per moment).
    static func lgrSet(record: Bool) {
        guard record, celebrations else {
            play(.set, gym: gymMode)
            return
        }
        guard hapticsOn, !Motion.uiTesting else { return }
        lastCustom = Date()
        lgrPattern(recordEvents(gym: gymMode, lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled,
                                reduceMotion: UIAccessibility.isReduceMotionEnabled))
    }

    /// How long the medal falls before its ribbon catches it
    /// (BruutHangingMedal), in ms.
    static let medalFall: Double = 230

    /// A record's tick: Set under the finger, then Medal when the medal
    /// lands. Under Reduce Motion the medal is simply there, so it answers
    /// the tap alone; Low Power keeps the one strongest beat.
    static func recordEvents(gym: Bool, lowPower: Bool, reduceMotion: Bool)
        -> [(ms: Double, intensity: Float, sharpness: Float)] {
        let gain: Float = gym ? 1.2 : 1
        var list = Haptic.medal.events
        if lowPower, let strongest = list.max(by: { $0.intensity < $1.intensity }) {
            list = [(ms: 0, intensity: strongest.intensity, sharpness: strongest.sharpness)]
        } else if !reduceMotion {
            list = Haptic.set.events + list.map { (ms: $0.ms + medalFall, intensity: $0.intensity, sharpness: $0.sharpness) }
        }
        return list.map { (ms: $0.ms, intensity: min(1, $0.intensity * gain), sharpness: $0.sharpness) }
    }

    /// The record's medal catches on its ribbon: Medal (Set with
    /// Celebrations off) and the clink when it's on. `ownTap` is false on a
    /// page that drops it by itself, so the 2 s rule can drop it.
    static func lgrMedalCatch(ownTap: Bool = true) {
        play(.medal, ownTap: ownTap, gym: gymMode, celebrations: celebrations)
        if recordClink, celebrations { playTone(.clink, gain: 0.5) }
    }

    /// Finish: the system success and, when it's on, the rack.
    static func lgrDone() {
        play(.done)
        if finishSound, celebrations { playTone(.rack, gain: 0.7) }
    }

    /// Plate's intensity and sharpness for one plate (motion spec section 3).
    static func plateFeel(_ plate: Double, kilograms: Bool) -> (intensity: Float, sharpness: Float) {
        if kilograms {
            switch plate {
            case 20...: return (1.00, 0.20)
            case 15..<20: return (0.85, 0.25)
            case 10..<15: return (0.70, 0.30)
            case 5..<10: return (0.50, 0.45)
            case 2.5..<5: return (0.38, 0.55)
            default: return (0.30, 0.60)
            }
        }
        switch plate {
        case 45...: return (1.00, 0.20)
        case 35..<45: return (0.85, 0.25)
        case 25..<35: return (0.70, 0.30)
        case 10..<25: return (0.50, 0.45)
        case 5..<10: return (0.38, 0.55)
        default: return (0.30, 0.60)
        }
    }

    /// The events Plate plays for a side's plates, heaviest first: one
    /// transient per plate, 70 ms apart, after the gym-mode and Low Power
    /// rules. Kept apart from the motor so it can be tested.
    static func plateEvents(_ plates: [Double], kilograms: Bool, gym: Bool, lowPower: Bool)
        -> [(ms: Double, intensity: Float, sharpness: Float)] {
        var list = plates.enumerated().map { i, p in
            let f = plateFeel(p, kilograms: kilograms)
            return (ms: Double(i) * 70, intensity: f.intensity, sharpness: f.sharpness)
        }
        if lowPower, let strongest = list.max(by: { $0.intensity < $1.intensity }) {
            list = [(ms: 0, intensity: strongest.intensity, sharpness: strongest.sharpness)]
        }
        let gain: Float = gym ? 1.2 : 1
        return list.map { (ms: $0.ms, intensity: min(1, $0.intensity * gain), sharpness: $0.sharpness) }
    }

    /// Plates seating on the bar (the Plates page opening, a unit switch).
    static func lgrPlates(_ plates: [Double], kilograms: Bool) {
        guard hapticsOn, !Motion.uiTesting, !plates.isEmpty else { return }
        let list = plateEvents(plates, kilograms: kilograms, gym: gymMode,
                               lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
        lgrPattern(list)
    }

    private static func lgrPattern(_ list: [(ms: Double, intensity: Float, sharpness: Float)]) {
        playPattern((events: list.map { Patterns.tap($0.ms / 1000, $0.intensity, $0.sharpness) }, curves: []))
    }
}
