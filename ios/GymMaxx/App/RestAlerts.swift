import ActivityKit
import AVFoundation
import UIKit
import UserNotifications

/// Everything that tells you rest is over.
/// - Lock screen and Dynamic Island: a Live Activity for the whole workout,
///   showing the rest countdown and the next set.
/// - App open: a short beep and a haptic. The beep uses the playback
///   category mixed with other audio, so it plays with the ring switch on
///   silent and ducks your music for a moment instead of stopping it.
/// - App away or phone locked: an AlarmKit alarm, which sounds through
///   silent mode and Focus. If alarms aren't allowed, a time-sensitive
///   notification instead.
@MainActor
final class RestAlerts {
    static let shared = RestAlerts()

    private var activity: Activity<RestActivityAttributes>?
    private var player: AVAudioPlayer?
    private let notificationID = "rest-end"
    private var pendingEnd: Date?
    private var pendingNext = ""
    private var inBackground = false
    private var testing: Bool { Motion.uiTesting }

    /// Ask for alarms and notifications once, ready the sound.
    func prepare() {
        guard !testing else { return }
        RestAlarm.shared.prepare()
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        if player == nil, let data = Self.beepWAV() {
            player = try? AVAudioPlayer(data: data)
            player?.prepareToPlay()
        }
    }

    // MARK: Rest

    func restStarted(lift: String, next: String, ends: Date, total: Int, workoutStart: Date) {
        guard !testing else { return }
        pendingEnd = ends
        pendingNext = next
        let state = RestActivityAttributes.ContentState(
            lift: lift, next: next,
            restStarts: ends.addingTimeInterval(-TimeInterval(total)), restEnds: ends, resting: true)
        update(state, workoutStart: workoutStart)
        if inBackground { armBackgroundAlert() }
    }

    func restCancelled(workoutStart: Date, lift: String) {
        guard !testing else { return }
        pendingEnd = nil
        disarmBackgroundAlert()
        let state = RestActivityAttributes.ContentState(
            lift: lift, next: "", restStarts: .now, restEnds: .now, resting: false)
        update(state, workoutStart: workoutStart)
    }

    /// The app is open when rest ends: beep and buzz here.
    func restEndedInForeground() {
        guard !testing else { return }
        pendingEnd = nil
        disarmBackgroundAlert()
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, options: [.mixWithOthers, .duckOthers])
        try? session.setActive(true)
        player?.currentTime = 0
        player?.play()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    func endActivity() {
        pendingEnd = nil
        disarmBackgroundAlert()
        guard let activity else { return }
        self.activity = nil
        let id = activity.id
        Task {
            for a in Activity<RestActivityAttributes>.activities where a.id == id {
                await a.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    // MARK: App moving away and back

    func appMovedToBackground() {
        inBackground = true
        armBackgroundAlert()
    }

    func appCameBack() {
        inBackground = false
        disarmBackgroundAlert()
    }

    private func armBackgroundAlert() {
        guard !testing, let end = pendingEnd, end > .now else { return }
        let next = pendingNext
        Task {
            let alarmSet = await RestAlarm.shared.schedule(at: end, next: next)
            if !alarmSet { scheduleNotification(at: end, next: next) }
        }
    }

    private func disarmBackgroundAlert() {
        RestAlarm.shared.cancel()
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [notificationID])
    }

    // MARK: Live Activity

    private func update(_ state: RestActivityAttributes.ContentState, workoutStart: Date) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let content = ActivityContent(state: state, staleDate: nil)
        if let activity {
            let id = activity.id
            Task {
                for a in Activity<RestActivityAttributes>.activities where a.id == id {
                    await a.update(content)
                }
            }
        } else {
            let attributes = RestActivityAttributes(workoutName: Mock.workoutName, workoutStart: workoutStart)
            activity = try? Activity.request(attributes: attributes, content: content, pushType: nil)
        }
    }

    // MARK: Notification fallback

    private func scheduleNotification(at date: Date, next: String) {
        guard NotificationKind.rest.isOn else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationID])
        let content = UNMutableNotificationContent()
        let text = NotificationPlanner.rest(next: next)
        content.title = text.title
        content.body = text.body(raw: NotificationPlanner.usesRaw)
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
        center.add(UNNotificationRequest(identifier: notificationID, content: content, trigger: trigger))
    }

    // MARK: Sound

    /// Two short 880 Hz pips as a 16-bit mono WAV, built in memory.
    private static func beepWAV() -> Foundation.Data? {
        let rate = 44_100
        var samples = [Int16]()
        for pip in 0..<2 {
            let tone = Int(Double(rate) * 0.12), gap = Int(Double(rate) * 0.08)
            for i in 0..<tone {
                let t = Double(i) / Double(rate)
                let fade = min(1, Double(i) / 400, Double(tone - i) / 400)
                samples.append(Int16(sin(2 * .pi * 880 * t) * 0.6 * fade * Double(Int16.max)))
            }
            if pip == 0 { samples += Array(repeating: Int16(0), count: gap) }
        }
        var data = Foundation.Data()
        func put32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        func put16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        let bytes = samples.count * 2
        data.append(contentsOf: Array("RIFF".utf8)); put32(UInt32(36 + bytes))
        data.append(contentsOf: Array("WAVEfmt ".utf8)); put32(16)
        put16(1); put16(1)
        put32(UInt32(rate)); put32(UInt32(rate * 2))
        put16(2); put16(16)
        data.append(contentsOf: Array("data".utf8)); put32(UInt32(bytes))
        for s in samples { put16(UInt16(bitPattern: s)) }
        return data
    }
}
