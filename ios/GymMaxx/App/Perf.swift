import SwiftUI
import QuartzCore
import Darwin

/// Speed checks for CI. Off unless the app is launched with -measure.
///
/// A display link watches every frame. A frame that lands more than half a
/// frame late is a hitch, and the time past its slot is hitch time. Hitch
/// time per second of watching is the hitch rate Apple reports (ms/s).
/// Launch is process start to the first frame of the root view.
///
/// The numbers go into a tiny label in its own window, so a UI test can read
/// them over any sheet or cover.
@MainActor
final class Perf: NSObject {
    static let on = Motion.uiTesting && ProcessInfo.processInfo.arguments.contains("-measure")
    static let shared = Perf()

    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var frames = 0
    private var hitches = 0
    private var hitchTime: Double = 0
    private var watched: Double = 0
    private var longest: Double = 0
    private var launchMS: Double = 0
    private var ticks = 0
    private var window: UIWindow?
    private let label = UILabel()

    /// Seconds since 1970 when this process started.
    nonisolated static func processStart() -> Double? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0 else { return nil }
        let t = info.kp_proc.p_un.__p_starttime
        return Double(t.tv_sec) + Double(t.tv_usec) / 1_000_000
    }

    /// Called when the root view first appears; the next frame is the first one shown.
    static func rootAppeared() {
        guard on, shared.launchMS == 0 else { return }
        shared.start()
        let once = CADisplayLink(target: FirstFrame.shared, selector: #selector(FirstFrame.tick(_:)))
        once.add(to: .main, forMode: .common)
    }

    private final class FirstFrame: NSObject {
        static let shared = FirstFrame()
        @objc func tick(_ l: CADisplayLink) {
            l.invalidate()
            if let start = Perf.processStart() {
                Perf.shared.launchMS = (Date().timeIntervalSince1970 - start) * 1000
                Perf.shared.publish()
            }
        }
    }

    private func start() {
        guard link == nil else { return }
        let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        l.add(to: .main, forMode: .common)
        link = l
        attachLabel()
    }

    @objc private func tick(_ l: CADisplayLink) {
        defer { last = l.timestamp }
        guard last > 0 else { return }
        let dt = l.timestamp - last
        let slot = max(l.targetTimestamp - l.timestamp, 1.0 / 120)
        frames += 1
        watched += dt
        if dt > slot * 1.5 {
            hitches += 1
            hitchTime += dt - slot
            longest = max(longest, dt * 1000)
        }
        ticks += 1
        if ticks % 15 == 0 { publish() }
    }

    private func publish() {
        label.text = String(format: "frames=%d hitches=%d hitchms=%.1f secs=%.3f longest=%.1f launch=%.0f",
                            frames, hitches, hitchTime * 1000, watched, longest, launchMS)
        label.accessibilityLabel = label.text
    }

    private func attachLabel() {
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let w = UIWindow(windowScene: scene)
        w.frame = CGRect(x: 0, y: 0, width: 4, height: 4)
        w.windowLevel = .alert + 1
        w.isUserInteractionEnabled = false
        w.backgroundColor = .clear
        let vc = UIViewController()
        vc.view.backgroundColor = .clear
        label.frame = CGRect(x: 0, y: 0, width: 4, height: 4)
        label.textColor = .clear
        label.isAccessibilityElement = true
        label.accessibilityIdentifier = "perfMeter"
        vc.view.addSubview(label)
        w.rootViewController = vc
        w.isHidden = false
        window = w
        publish()
    }
}
