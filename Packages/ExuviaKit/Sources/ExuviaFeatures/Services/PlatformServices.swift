import Foundation
import AVFoundation
import UserNotifications
import ExuviaCore
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Haptics

public enum HapticKind: Sendable { case tap, step, success, warning, segment, soft }

@MainActor
public protocol Haptics: AnyObject {
    var isEnabled: Bool { get set }
    func play(_ kind: HapticKind)
}

@MainActor
public final class SystemHaptics: Haptics {
    public var isEnabled = true
    public init() {}
    public func play(_ kind: HapticKind) {
        guard isEnabled else { return }
        #if os(iOS)
        switch kind {
        case .tap: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .step: UISelectionFeedbackGenerator().selectionChanged()
        case .soft: UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.6)
        case .segment: UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.7)
        case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
        #endif
    }
}

// MARK: - Voice guidance

/// Spoken guidance using on-device speech synthesis, so activities can be
/// followed without looking at the screen. Ducks other audio while speaking.
///
/// Background note: speech continues while the screen is locked only if the
/// app declares the `audio` background mode AND the session is active; this is
/// configured but must be verified on a physical device (see KNOWN_LIMITATIONS.md).
@MainActor
public final class VoiceGuide: NSObject {
    private let synthesizer = AVSpeechSynthesizer()
    public var isEnabled = true

    public override init() { super.init() }

    public func prepare() {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
    }

    public func speak(_ text: String, language: String) {
        guard isEnabled, !text.isEmpty else { return }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: language == "es" ? "es-ES" : "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.92
        utterance.pitchMultiplier = 0.95
        utterance.postUtteranceDelay = 0.15
        synthesizer.speak(utterance)
    }

    public func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }
}

// MARK: - Notifications

/// Local notifications only. Copy is calm and never guilt-inducing.
@MainActor
public final class NotificationService {
    private let center = UNUserNotificationCenter.current()
    public init() {}

    @discardableResult
    public func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    public func scheduleOfflineEnd(sessionId: UUID, at date: Date, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let interval = max(1, date.timeIntervalSinceNow)
        let request = UNNotificationRequest(identifier: "offline.\(sessionId.uuidString)", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false))
        center.add(request)
    }

    public func cancelOffline(sessionId: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: ["offline.\(sessionId.uuidString)"])
    }

    public func scheduleDailyReminder(minuteOfDay: Int, title: String, body: String) {
        center.removePendingNotificationRequests(withIdentifiers: ["daily"])
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        var components = DateComponents()
        components.hour = minuteOfDay / 60
        components.minute = minuteOfDay % 60
        center.add(UNNotificationRequest(identifier: "daily", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true)))
    }

    public func scheduleRitualReminder(_ ritual: Ritual, body: String) {
        cancelRitualReminders(ritual.id)
        guard let minute = ritual.schedule.reminderMinute, ritual.isActive else { return }
        let content = UNMutableNotificationContent()
        content.title = ritual.title
        content.body = body
        let weekdays: [Int]
        switch ritual.schedule.frequency {
        case .weekdays(let days): weekdays = days.sorted()
        default: weekdays = Array(1...7)
        }
        for iso in weekdays {
            var components = DateComponents()
            components.hour = minute / 60
            components.minute = minute % 60
            components.weekday = iso == 7 ? 1 : iso + 1
            center.add(UNNotificationRequest(identifier: "ritual.\(ritual.id.uuidString).\(iso)", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true)))
        }
    }

    public func cancelRitualReminders(_ id: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: (1...7).map { "ritual.\(id.uuidString).\($0)" })
    }

    public func cancelDaily() {
        center.removePendingNotificationRequests(withIdentifiers: ["daily"])
    }

    public func cancelAll() {
        center.removeAllPendingNotificationRequests()
    }
}
