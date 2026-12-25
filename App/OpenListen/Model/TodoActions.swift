import BeePipeline
import Foundation
import SwiftData

/// What you do with a to-do, in one place so Reminders and the morning brief stay in step.
extension BeeStore {
    /// Firm suggestions you made yourself go straight onto the list. Off by default: the research found
    /// unconfirmed items in a task list cost more trust than a short inbox does.
    static let autoAcceptKey = "todos.autoAcceptFirm"

    private var mainContext: ModelContext { container.mainContext }

    func accept(_ todo: TodoItem) {
        todo.state = .accepted
        todo.dismissReason = nil
        try? mainContext.save()
        reminders.push(todo)
        refreshBrief()
    }

    func dismiss(_ todo: TodoItem, because reason: TodoItem.DismissReason?) {
        todo.state = .dismissed
        todo.dismissReason = reason
        try? mainContext.save()
        reminders.remove(todo)
        refreshBrief()
    }

    func setDone(_ todo: TodoItem, _ done: Bool) {
        todo.state = done ? .done : .accepted
        try? mainContext.save()
        reminders.push(todo)
        refreshBrief()
    }

    /// "Looks done?" answered: done, or not yet (the hint goes away).
    func confirmDone(_ todo: TodoItem, _ done: Bool) {
        if done { todo.state = .done }
        todo.looksDoneQuote = nil
        todo.looksDoneTime = nil
        try? mainContext.save()
        reminders.push(todo)
        refreshBrief()
    }

    /// Back to the inbox, out of Reminders.
    func reopen(_ todo: TodoItem) {
        todo.state = .inbox
        todo.dismissReason = nil
        try? mainContext.save()
        reminders.remove(todo)
        refreshBrief()
    }

    /// A to-do you typed yourself: straight onto the list.
    func add(_ task: String, due: Date?, hasTime: Bool) {
        let item = Commitment(kind: .noteToSelf, task: task, quote: "", line: 0, speaker: "Me", timePhrase: "",
                              due: due, dueHasTime: due != nil && hasTime)
        let todo = TodoItem(item, quoteTime: nil, created: .now)
        todo.state = .accepted
        mainContext.insert(todo)
        try? mainContext.save()
        reminders.push(todo)
        refreshBrief()
    }

    func edit(_ todo: TodoItem, task: String, due: Date?, hasTime: Bool) {
        todo.task = task
        todo.dueDate = due
        todo.dueHasTime = due != nil && hasTime
        try? mainContext.save()
        reminders.push(todo)
        refreshBrief()
    }

    /// Reschedules tomorrow's (or this morning's) brief with what's known now.
    func refreshBrief() {
        let all = (try? mainContext.fetch(FetchDescriptor<TodoItem>())) ?? []
        let calendar = Calendar.current
        let hour = UserDefaults.standard.integer(forKey: Alerts.morningHourKey)
        let briefDay = calendar.component(.hour, from: .now) < hour ? calendar.startOfDay(for: .now) : calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: .now))!
        let mine = all.filter { $0.state == .accepted && !$0.isWaitingOn }
        let due = mine.filter { $0.dueDate.map { calendar.isDate($0, inSameDayAs: briefDay) } ?? false }
            .map { todo in todo.dueHasTime ? "\(todo.task) (\(todo.dueDate!.formatted(date: .omitted, time: .shortened)))" : todo.task }
        let overdue = mine.filter { ($0.dueDate.map { calendar.startOfDay(for: $0) < briefDay }) ?? false }.count
        let waiting = all.filter { $0.isWaitingOn && $0.state == .accepted }.count
        let suggestions = all.filter { $0.state == .inbox }.count
        alerts.morningBrief(due: due, overdue: overdue, waiting: waiting, suggestions: suggestions)
        alerts.weeklyReview(toCheck: suggestions, overdue: overdue)
        watch?.push()
    }
}
