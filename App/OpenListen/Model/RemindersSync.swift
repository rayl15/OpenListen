import BeePipeline
import EventKit
import Foundation
import Observation
import SwiftData

/// Sends accepted to-dos to Apple Reminders, one way, into a list called "OpenListen". OpenListen stays
/// the source of truth: only accepted items go (never suggestions), and ticking one off in Reminders
/// marks it done here. Waiting-on items stay in OpenListen: they're someone else's to do.
@MainActor @Observable
final class RemindersSync {
    static let enabledKey = "todos.syncReminders"
    static let listName = "OpenListen"

    private(set) var enabled: Bool
    var problem: String?

    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private var observer: NSObjectProtocol?

    init(context: ModelContext) {
        self.context = context
        enabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
            && EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
        if enabled { observe() }
    }

    /// Asks for access, then sends everything already accepted.
    func enable() async {
        problem = nil
        do {
            guard try await store.requestFullAccessToReminders() else {
                problem = "Reminders access is off for OpenListen. Turn it on in Settings › Privacy › Reminders."
                return
            }
        } catch {
            problem = error.localizedDescription
            return
        }
        enabled = true
        UserDefaults.standard.set(true, forKey: Self.enabledKey)
        observe()
        let accepted = TodoItem.State.accepted.rawValue
        for todo in (try? context.fetch(FetchDescriptor<TodoItem>(predicate: #Predicate { $0.stateRaw == accepted }))) ?? [] {
            push(todo)
        }
    }

    /// Stops sending. Reminders already there stay.
    func disable() {
        enabled = false
        UserDefaults.standard.set(false, forKey: Self.enabledKey)
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
    }

    /// Creates or updates the reminder for an accepted (or done) to-do; removes it for anything else.
    func push(_ todo: TodoItem) {
        guard enabled else { return }
        guard !todo.isWaitingOn, todo.state == .accepted || todo.state == .done else {
            remove(todo)
            return
        }
        do {
            let reminder = todo.reminderID.flatMap { store.calendarItem(withIdentifier: $0) as? EKReminder }
                ?? EKReminder(eventStore: store)
            if reminder.calendar == nil { reminder.calendar = try list() }
            reminder.title = todo.task
            var notes = "\u{201C}\(todo.quote)\u{201D}"
            if let conversation = todo.conversation {
                notes += "\n\(todo.origin), \(conversation.start.formatted(date: .abbreviated, time: .shortened)): \(conversation.displayTitle)"
            }
            reminder.notes = notes
            if let due = todo.dueDate {
                let parts: Set<Calendar.Component> = todo.dueHasTime ? [.year, .month, .day, .hour, .minute] : [.year, .month, .day]
                reminder.dueDateComponents = Calendar.current.dateComponents(parts, from: due)
                // An alarm only when a time was said.
                reminder.alarms = todo.dueHasTime ? [EKAlarm(absoluteDate: due)] : nil
            } else {
                reminder.dueDateComponents = nil
                reminder.alarms = nil
            }
            reminder.isCompleted = todo.state == .done
            try store.save(reminder, commit: true)
            todo.reminderID = reminder.calendarItemIdentifier
            try? context.save()
        } catch {
            problem = "Couldn't save to Reminders: \(error.localizedDescription)"
        }
    }

    func remove(_ todo: TodoItem) {
        guard enabled, let id = todo.reminderID else { return }
        if let reminder = store.calendarItem(withIdentifier: id) as? EKReminder {
            try? store.remove(reminder, commit: true)
        }
        todo.reminderID = nil
        try? context.save()
    }

    /// Mirrors changes made in Reminders: ticked off, unticked, renamed, or deleted there.
    func pull() {
        guard enabled else { return }
        let all = (try? context.fetch(FetchDescriptor<TodoItem>(predicate: #Predicate { $0.reminderID != nil }))) ?? []
        for todo in all {
            guard let id = todo.reminderID else { continue }
            guard let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else {
                // Deleted in Reminders: keep the to-do, forget the link.
                todo.reminderID = nil
                continue
            }
            if reminder.isCompleted, todo.state == .accepted { todo.state = .done }
            if !reminder.isCompleted, todo.state == .done { todo.state = .accepted }
            if let title = reminder.title, !title.isEmpty, title != todo.task { todo.task = title }
        }
        try? context.save()
    }

    private func observe() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.pull() }
        }
    }

    // MARK: medicine reminders

    /// Repeating reminders for a medicine, one per time of day, from `start` until the end of `until`.
    /// Separate from to-do sync: asks for access if needed, but doesn't turn sync on.
    func addMedicine(title: String, notes: String, times: [DateComponents], weekly: Bool, start: Date, until: Date?) async throws -> [String] {
        if EKEventStore.authorizationStatus(for: .reminder) != .fullAccess {
            guard try await store.requestFullAccessToReminders() else { throw RemindersError.noAccess }
        }
        let calendar = Calendar.current
        let list = try list()
        let end = until.map { EKRecurrenceEnd(end: calendar.date(bySettingHour: 23, minute: 59, second: 0, of: $0) ?? $0) }
        var ids: [String] = []
        for time in times {
            guard var first = calendar.date(bySettingHour: time.hour ?? 9, minute: time.minute ?? 0, second: 0, of: start) else { continue }
            // The first one still to come.
            while first < .now { first = calendar.date(byAdding: .day, value: weekly ? 7 : 1, to: first)! }
            if let until, calendar.startOfDay(for: first) > calendar.startOfDay(for: until) { continue }
            let reminder = EKReminder(eventStore: store)
            reminder.calendar = list
            reminder.title = title
            reminder.notes = notes
            reminder.dueDateComponents = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: first)
            reminder.addAlarm(EKAlarm(absoluteDate: first))
            reminder.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: weekly ? .weekly : .daily, interval: 1, end: end))
            try store.save(reminder, commit: false)
            ids.append(reminder.calendarItemIdentifier)
        }
        try store.commit()
        return ids
    }

    func removeMedicine(_ ids: [String]) {
        for id in ids {
            if let reminder = store.calendarItem(withIdentifier: id) as? EKReminder {
                try? store.remove(reminder, commit: false)
            }
        }
        try? store.commit()
    }

    /// The "OpenListen" list, made on first use in the default account.
    private func list() throws -> EKCalendar {
        if let existing = store.calendars(for: .reminder).first(where: { $0.title == Self.listName }) { return existing }
        let calendar = EKCalendar(for: .reminder, eventStore: store)
        calendar.title = Self.listName
        guard let source = store.defaultCalendarForNewReminders()?.source ?? store.sources.first(where: { $0.sourceType == .local }) else {
            throw RemindersError.noAccount
        }
        calendar.source = source
        try store.saveCalendar(calendar, commit: true)
        return calendar
    }

    enum RemindersError: LocalizedError {
        case noAccount, noAccess
        var errorDescription: String? {
            switch self {
            case .noAccount: "There's no Reminders account on this iPhone."
            case .noAccess: "Reminders access is off for OpenListen. Turn it on in Settings › Privacy › Reminders."
            }
        }
    }
}
