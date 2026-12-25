import Foundation
import OpenListenAgent
import OpenListenAI
#if canImport(EventKit)
import EventKit

/// Calendar and Reminders on the iPhone through EventKit. No account or network of OpenListen's own:
/// whatever accounts the phone already syncs (iCloud, Google, Exchange). Creating anything asks first.
/// The app needs NSCalendarsFullAccessUsageDescription and NSRemindersFullAccessUsageDescription.
public struct AppleCalendarConnector: Connector {
    final class Store: @unchecked Sendable {
        let store = EKEventStore()
    }

    let box = Store()
    public var id: String { "apple.calendar" }
    public var displayName: String { "Calendar & Reminders" }
    public var summary: String { "Your iPhone's calendars and reminder lists. Adds items only after you confirm." }

    public init() {}

    public func tools() async throws -> [any AgentTool] {
        let box = box
        let listEvents = ClosureTool(
            ToolSpec(
                name: "calendar_events",
                description: "List calendar events between two dates (ISO 8601, e.g. 2026-12-24T09:00:00).",
                parameters: Schema.object([
                    "from": Schema.string("Start, ISO 8601. Default: now"),
                    "to": Schema.string("End, ISO 8601. Default: 24 hours after the start"),
                ])
            )
        ) { arguments in
            guard try await box.store.requestFullAccessToEvents() else { throw ToolError("Calendar access is off for OpenListen.") }
            let start = Self.date(arguments["from"]?.string) ?? .now
            let end = Self.date(arguments["to"]?.string) ?? start.addingTimeInterval(86_400)
            let predicate = box.store.predicateForEvents(withStart: start, end: end, calendars: nil)
            let events = box.store.events(matching: predicate).sorted { $0.startDate < $1.startDate }
            if events.isEmpty { return "No events." }
            let style = Date.FormatStyle(date: .abbreviated, time: .shortened)
            return events.prefix(20).map { event in
                "- \(event.startDate.formatted(style))–\(event.endDate.formatted(date: .omitted, time: .shortened)): \(event.title ?? "Untitled")\(event.location.map { " @ \($0)" } ?? "")"
            }.joined(separator: "\n")
        }
        let addEvent = ClosureTool(
            ToolSpec(
                name: "calendar_add_event",
                description: "Add an event to the default calendar.",
                parameters: Schema.object([
                    "title": Schema.string("Event title"),
                    "start": Schema.string("Start, ISO 8601"),
                    "minutes": Schema.integer("Length in minutes (default 30)"),
                    "location": Schema.string("Where, if said"),
                ], required: ["title", "start"])
            ),
            risk: .write,
            preview: { arguments in
                let start = Self.date(arguments["start"]?.string)
                return ActionPreview(toolName: "calendar_add_event", title: "Add “\(arguments["title"]?.string ?? "")” to your calendar",
                                     detail: "\(start?.formatted(date: .complete, time: .shortened) ?? "unknown time"), \(arguments["minutes"]?.int ?? 30) min\(arguments["location"]?.string.map { "\n\($0)" } ?? "")",
                                     risk: .write, arguments: arguments)
            }
        ) { arguments in
            guard try await box.store.requestFullAccessToEvents() else { throw ToolError("Calendar access is off for OpenListen.") }
            guard let start = Self.date(arguments["start"]?.string) else { throw ToolError("Couldn't read the start time.") }
            let event = EKEvent(eventStore: box.store)
            event.title = try arguments.required("title")
            event.startDate = start
            event.endDate = start.addingTimeInterval(Double(arguments["minutes"]?.int ?? 30) * 60)
            event.location = arguments["location"]?.string
            event.calendar = box.store.defaultCalendarForNewEvents
            try box.store.save(event, span: .thisEvent)
            return "Added."
        }
        let addReminder = ClosureTool(
            ToolSpec(
                name: "reminders_add",
                description: "Add a reminder (a to-do) to the default Reminders list.",
                parameters: Schema.object([
                    "title": Schema.string("What to do, as a short imperative"),
                    "due": Schema.string("When, ISO 8601, if a time was given"),
                    "notes": Schema.string("Extra detail, e.g. the quote it came from"),
                ], required: ["title"])
            ),
            risk: .write,
            preview: { arguments in
                ActionPreview(toolName: "reminders_add", title: "Add reminder “\(arguments["title"]?.string ?? "")”",
                              detail: Self.date(arguments["due"]?.string).map { "Due \($0.formatted(date: .complete, time: .shortened))" } ?? "No due date",
                              risk: .write, arguments: arguments)
            }
        ) { arguments in
            guard try await box.store.requestFullAccessToReminders() else { throw ToolError("Reminders access is off for OpenListen.") }
            let reminder = EKReminder(eventStore: box.store)
            reminder.title = try arguments.required("title")
            reminder.notes = arguments["notes"]?.string
            reminder.calendar = box.store.defaultCalendarForNewReminders()
            if let due = Self.date(arguments["due"]?.string) {
                reminder.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: due)
                reminder.addAlarm(EKAlarm(absoluteDate: due))
            }
            try box.store.save(reminder, commit: true)
            return "Added."
        }
        return [listEvents, addEvent, addReminder]
    }

    /// ISO 8601 with or without a zone (a time without one is local).
    static func date(_ text: String?) -> Date? {
        guard let text, !text.isEmpty else { return nil }
        if let date = try? Date(text, strategy: .iso8601) { return date }
        let local = DateFormatter()
        local.locale = Locale(identifier: "en_US_POSIX")
        for format in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd"] {
            local.dateFormat = format
            if let date = local.date(from: text) { return date }
        }
        return nil
    }
}
#endif
