import Foundation
import UserNotifications

/// Local notifications: low battery, "your Bee has been gone a while" and the day's digest. All are off
/// until turned on in Settings.
final class Alerts: NSObject, UNUserNotificationCenterDelegate {
    static let lowBatteryKey = "alerts.lowBattery"
    static let thresholdKey = "alerts.lowBatteryThreshold"
    static let disconnectKey = "alerts.disconnect"
    static let digestKey = "alerts.digest"
    /// Hour of the evening digest (default 9 pm).
    static let digestHourKey = "alerts.digestHour"
    static let morningKey = "alerts.morning"
    /// Hour of the morning brief (default 8 am).
    static let morningHourKey = "alerts.morningHour"
    static let defaultThreshold = 20
    /// A disconnect only alerts if the Bee stays away this long, so walking out of range briefly is quiet.
    static let disconnectGrace: TimeInterval = 60

    private let center = UNUserNotificationCenter.current()
    private let defaults = UserDefaults.standard
    private var lowBatteryNotified = false
    private let disconnectID = "bee.disconnected"
    static let draftCategory = "vision.draft"
    static let approveAction = "vision.approve"
    static let declineAction = "vision.decline"
    /// Approve or Decline on a draft's notification: the card's id, and which.
    var onDraftAnswer: @MainActor (UUID, Bool) async -> Void = { _, _ in }

    override init() {
        super.init()
        center.delegate = self
        // Approve needs the phone unlocked (Face ID): nobody else saves mail from your lock screen.
        let approve = UNNotificationAction(identifier: Alerts.approveAction, title: "Approve", options: [.authenticationRequired])
        let decline = UNNotificationAction(identifier: Alerts.declineAction, title: "Decline", options: [.destructive])
        center.setNotificationCategories([UNNotificationCategory(identifier: Alerts.draftCategory, actions: [approve, decline], intentIdentifiers: [])])
        defaults.register(defaults: [Alerts.thresholdKey: Alerts.defaultThreshold, Alerts.digestHourKey: 21, Alerts.morningHourKey: 8])
    }

    var threshold: Int { defaults.integer(forKey: Alerts.thresholdKey) }

    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func battery(percent: Int?, charging: Bool?, name: String) {
        guard let percent else { return }
        if charging == true || percent > threshold + 5 {
            lowBatteryNotified = false
            return
        }
        guard defaults.bool(forKey: Alerts.lowBatteryKey), percent <= threshold, !lowBatteryNotified else { return }
        lowBatteryNotified = true
        post(id: "bee.lowBattery", title: "\(name) battery low", body: "\(percent)% left. Put it on the charger soon.")
    }

    func disconnected(name: String) {
        guard defaults.bool(forKey: Alerts.disconnectKey) else { return }
        post(
            id: disconnectID,
            title: "\(name) disconnected",
            body: "It's been out of reach for a minute. It reconnects by itself when it's back in range.",
            after: Alerts.disconnectGrace
        )
    }

    /// The evening digest, once a day at the hour set, never after each processing run: the research found
    /// three batches a day beat a stream of pings. Commitments first: they're what people found useful.
    /// Each new digest of the day replaces the pending one; after the hour, it goes once.
    func digest(day: Date, headline: String, commitments: [String], emailsToDraft: Int = 0) {
        guard defaults.bool(forKey: Alerts.digestKey), Calendar.current.isDateInToday(day) else { return }
        var body = headline
        if !commitments.isEmpty {
            body += "\n" + commitments.prefix(3).map { "• \($0)" }.joined(separator: "\n")
            if commitments.count > 3 { body += "\n+\(commitments.count - 3) more" }
        }
        if emailsToDraft > 0 {
            body += "\n✉︎ \(emailsToDraft == 1 ? "1 promise" : "\(emailsToDraft) promises") can be drafted as an email in To-dos."
        }
        let title = commitments.isEmpty ? "Your day" : "Your day: \(commitments.count) to follow up"
        let id = "bee.digest.\(Int(day.timeIntervalSince1970))"
        schedule(id: id, title: title, body: body, hour: defaults.integer(forKey: Alerts.digestHourKey), on: day)
    }

    /// The morning brief: what's due today, what's overdue, what you're waiting on. Scheduled ahead with
    /// what's known now, and rescheduled whenever to-dos change.
    func morningBrief(due: [String], overdue: Int, waiting: Int, suggestions: Int) {
        let hour = defaults.integer(forKey: Alerts.morningHourKey)
        let calendar = Calendar.current
        let now = Date.now
        let day = calendar.component(.hour, from: now) < hour ? calendar.startOfDay(for: now) : calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        let id = "bee.morning.\(Int(day.timeIntervalSince1970))"
        guard defaults.bool(forKey: Alerts.morningKey), !(due.isEmpty && overdue == 0 && waiting == 0 && suggestions == 0) else {
            center.removePendingNotificationRequests(withIdentifiers: [id])
            return
        }
        var lines = due.prefix(4).map { "• \($0)" }
        if due.count > 4 { lines.append("+\(due.count - 4) more") }
        var extras: [String] = []
        if overdue > 0 { extras.append("\(overdue) overdue") }
        if waiting > 0 { extras.append("waiting on \(waiting)") }
        if suggestions > 0 { extras.append("\(suggestions) to check") }
        if !extras.isEmpty { lines.append(extras.joined(separator: " · ")) }
        let title = due.isEmpty ? "Good morning" : "Today: \(due.count) to do"
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = lines.joined(separator: "\n")
        content.threadIdentifier = "brief"
        var parts = calendar.dateComponents([.year, .month, .day], from: day)
        parts.hour = hour
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
    }

    static let weeklyKey = "alerts.weekly"

    /// Sunday at 6 pm: a nudge to do the weekly review, with what's waiting in it.
    func weeklyReview(toCheck: Int, overdue: Int) {
        let calendar = Calendar.current
        var parts = DateComponents()
        parts.weekday = 1
        parts.hour = 18
        guard let next = calendar.nextDate(after: .now, matching: parts, matchingPolicy: .nextTime) else { return }
        let id = "bee.weekly.\(Int(next.timeIntervalSince1970))"
        guard defaults.bool(forKey: Alerts.weeklyKey) else {
            center.removePendingNotificationRequests(withIdentifiers: [id])
            return
        }
        let content = UNMutableNotificationContent()
        content.title = "Weekly review"
        var bits: [String] = []
        if toCheck > 0 { bits.append("\(toCheck) to check") }
        if overdue > 0 { bits.append("\(overdue) overdue") }
        content.body = bits.isEmpty ? "Five minutes to look back at your week and ahead at the next." : bits.joined(separator: " · ") + ". Five minutes to clear it."
        content.threadIdentifier = "digest"
        center.add(UNNotificationRequest(identifier: id, content: content,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: calendar.dateComponents([.year, .month, .day, .hour], from: next), repeats: false)))
    }

    private func schedule(id: String, title: String, body: String, hour: Int, on day: Date) {
        let calendar = Calendar.current
        guard let at = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.threadIdentifier = "digest"
        if at > .now {
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: at)
            center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
            return
        }
        // Past the hour: send it once, if today's hasn't gone already.
        Task {
            let delivered = await center.deliveredNotifications().contains { $0.request.identifier == id }
            if !delivered, defaults.string(forKey: "alerts.lastDigest") != id {
                defaults.set(id, forKey: "alerts.lastDigest")
                content.sound = .default
                try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
            }
        }
    }

    /// The assistant's answer, or a draft to approve, for a command answered while the app wasn't on screen.
    func assistant(_ notice: AssistantNotice) {
        VoiceFeedback.clearHeard()
        let content = UNMutableNotificationContent()
        content.sound = .default
        content.threadIdentifier = "vision"
        switch notice {
        case let .answer(name, text):
            content.title = name
            content.body = text
            center.add(UNNotificationRequest(identifier: "vision.answer.\(UUID().uuidString)", content: content, trigger: nil))
        case let .draft(cardID, title, body):
            content.title = title
            content.body = String(body.prefix(600))
            content.categoryIdentifier = Alerts.draftCategory
            content.userInfo = ["card": cardID.uuidString]
            center.add(UNNotificationRequest(identifier: "vision.draft.\(cardID.uuidString)", content: content, trigger: nil))
        }
    }

    func requestAuthorizationIfNeeded() async {
        if await center.notificationSettings().authorizationStatus == .notDetermined { _ = await requestAuthorization() }
    }

    func reconnected() {
        center.removePendingNotificationRequests(withIdentifiers: [disconnectID])
    }

    private func post(id: String, title: String, body: String, after delay: TimeInterval? = nil) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = delay.map { UNTimeIntervalNotificationTrigger(timeInterval: $0, repeats: false) }
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    // Show alerts while the app is open too.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    // The completion-handler form, called back on the main thread: UIKit asserts that it is, and the async
    // form of this method calls it from a background thread (which crashed the app on every tap).
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        nonisolated(unsafe) let finish = completionHandler
        let content = response.notification.request.content
        let card = (content.userInfo["card"] as? String).flatMap(UUID.init(uuidString:))
        let approve: Bool? = switch response.actionIdentifier {
        case Alerts.approveAction: true
        case Alerts.declineAction: false
        default: nil // tapped: the app opens on the thread, where the card waits
        }
        Task { @MainActor in
            if content.categoryIdentifier == Alerts.draftCategory, let card, let approve {
                await self.onDraftAnswer(card, approve)
            }
            finish()
        }
    }
}
