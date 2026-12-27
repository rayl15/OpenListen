import BeePipeline
import SwiftUI

/// Set reminders for a medicine from a visit summary. Times are suggested from what the doctor said;
/// you check and change them, and nothing is saved until you tap Add.
struct MedicineReminderSheet: View {
    @Environment(BeeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var medicine: VisitSummary.Medicine
    var visitDate: Date
    var onSaved: ([String]) -> Void

    @State private var title = ""
    @State private var times: [Date] = []
    @State private var weekly = false
    @State private var start = Date.now
    @State private var hasEnd = false
    @State private var end = Date.now
    @State private var asNeeded = false
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Reminder", text: $title, axis: .vertical)
                } footer: {
                    if medicine.needsCheck {
                        Label("Some of this wasn't clearly heard. Check the prescription or ask your pharmacist before relying on it.", systemImage: "questionmark.circle")
                            .foregroundStyle(.orange)
                    }
                }
                Section {
                    ForEach($times, id: \.self) { $time in
                        DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                    }
                    .onDelete { times.remove(atOffsets: $0) }
                    Button("Add a Time", systemImage: "plus") {
                        times.append(Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now)!)
                    }
                    Toggle("Once a week", isOn: $weekly)
                } header: {
                    Text(weekly ? "Every week at" : "Every day at")
                } footer: {
                    if asNeeded {
                        Text("The doctor said to take this only when needed, so no times are suggested. Add one only if you want a regular reminder.")
                    } else if !medicine.frequency.isEmpty {
                        Text("Suggested from \u{201C}\(medicine.frequency)\u{201D}. Change the times to fit your day.")
                    }
                }
                Section {
                    DatePicker("Starts", selection: $start, displayedComponents: .date)
                    Toggle("Ends", isOn: $hasEnd)
                    if hasEnd {
                        DatePicker("Last day", selection: $end, in: start..., displayedComponents: .date)
                    }
                } footer: {
                    if !medicine.duration.isEmpty {
                        Text("The doctor said \u{201C}\(medicine.duration)\u{201D}.")
                    }
                }
                if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
                }
            }
            .navigationTitle("Medicine Reminder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { Task { await save() } }
                        .disabled(times.isEmpty || title.trimmingCharacters(in: .whitespaces).isEmpty || saving)
                }
            }
            .onAppear(perform: fill)
        }
    }

    private func fill() {
        guard title.isEmpty else { return }
        title = "Take \(medicine.name)" + (medicine.dose.isEmpty ? "" : " \(medicine.dose)") + (medicine.instructions.isEmpty ? "" : ", \(medicine.instructions)")
        let suggestion = MedicineSchedule.suggest(frequency: medicine.frequency, duration: medicine.duration, instructions: medicine.instructions)
        asNeeded = suggestion == nil
        times = (suggestion?.times ?? []).map { Calendar.current.date(bySettingHour: $0.hour, minute: $0.minute, second: 0, of: .now)! }
        weekly = suggestion?.weekly ?? false
        // Counted from the visit: a 5-day course that started at the clinic ends 4 days after it.
        let calendar = Calendar.current
        start = max(calendar.startOfDay(for: visitDate), calendar.startOfDay(for: .now))
        if let days = suggestion?.days ?? MedicineSchedule.days(in: medicine.duration) {
            hasEnd = true
            end = max(calendar.date(byAdding: .day, value: days - 1, to: calendar.startOfDay(for: visitDate))!, start)
        }
    }

    private func save() async {
        saving = true
        defer { saving = false }
        error = nil
        let calendar = Calendar.current
        let notes = "From your doctor visit on \(visitDate.formatted(date: .abbreviated, time: .omitted)): \u{201C}\(medicine.quote)\u{201D}\n\n\(VisitSummary.disclaimer)"
        do {
            let ids = try await store.reminders.addMedicine(
                title: title.trimmingCharacters(in: .whitespaces), notes: notes,
                times: Set(times.map { calendar.dateComponents([.hour, .minute], from: $0) }).sorted { ($0.hour!, $0.minute!) < ($1.hour!, $1.minute!) },
                weekly: weekly, start: start, until: hasEnd ? end : nil)
            guard !ids.isEmpty else {
                error = "Those times have all passed for this course."
                return
            }
            onSaved(ids)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
