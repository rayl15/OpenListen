import BeeKit
import BeeProtocol
import SwiftData
import SwiftUI

/// The first screen: whether what you're saying is being saved, and the one button that changes it.
/// Everything about the Bee itself is a level down, in Your Bee.
struct HomeView: View {
    @Environment(BeeStore.self) private var store

    var body: some View {
        NavigationStack {
            // Re-evaluated every couple of seconds: audio that stops arriving doesn't announce itself.
            TimelineView(.periodic(from: .now, by: 2)) { context in
                let status = CaptureStatus(store, now: context.date)
                ScrollView {
                    VStack(spacing: 28) {
                        StatusHero(status: status)
                        BeeCard()
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
                .background(GlowBackground(glow: status.glow ?? .clear))
            }
            .navigationTitle(store.known?.name ?? "Bee")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { BeeDetailsView() } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Your Bee")
                }
            }
            .refreshable { await store.refreshNow() }
        }
    }
}

extension CaptureStatus {
    /// The ring and the glow: green while it records, honey when it's ready and waiting, none when away.
    var glow: Color? {
        if let light { return light }
        if isWarning { return .orange }
        return isConnected ? .honey : nil
    }
}

private struct StatusHero: View {
    @Environment(BeeStore.self) private var store
    var status: CaptureStatus

    var body: some View {
        VStack(spacing: 22) {
            BeeArtwork(light: status.light, live: status.isLive, ring: status.glow)
                .frame(width: 200, height: 200)
                .opacity(status.isConnected ? 1 : 0.5)
                .padding(.vertical, 18)
                .animation(.smooth, value: status.isConnected)

            VStack(spacing: 8) {
                Text(status.title)
                    .font(.system(size: 44, weight: .bold))
                    .tracking(-0.8)
                    .foregroundStyle(status.isWarning ? Color.orange : Color.primary)
                    .contentTransition(.opacity)
                detail
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .animation(.smooth, value: status.title)

            if let action = status.action {
                button(action)
            }

            if let problem = store.captureProblem, status.isConnected {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }

            if case .away = status.kind {
                PairAgainHint()
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var detail: some View {
        if case let .recording(since) = status.kind {
            Text("\(status.detail) for \(Text(timerInterval: since...Date.distantFuture, countsDown: false).monospacedDigit())")
        } else {
            Text(status.detail)
        }
    }

    private func button(_ action: CaptureStatus.Action) -> some View {
        Button {
            switch action {
            case .mute: Task { await store.setMuted(true) }
            case .unmute: Task { await store.setMuted(false) }
            case .importKey: store.showKeyImport = true
            }
        } label: {
            HStack(spacing: 10) {
                if store.busy.contains(.mute) {
                    ProgressView().tint(action == .mute ? .primary : .black)
                } else {
                    Image(systemName: action == .mute ? "mic.slash.fill" : action == .unmute ? "mic.fill" : "key.fill")
                }
                Text(action == .mute ? "Mute" : action == .unmute ? "Unmute" : "Import Audio Key")
            }
            .font(.title3.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 17)
        }
        .modifier(ActionStyle(prominent: action != .mute))
        .disabled(store.busy.contains(.mute))
    }
}

/// Your Bee and today's recording, on one glass card.
private struct BeeCard: View {
    @Environment(BeeStore.self) private var store

    var body: some View {
        VStack(spacing: 0) {
            NavigationLink {
                BeeDetailsView()
            } label: {
                HStack(spacing: 14) {
                    BeeArtwork(light: nil).frame(width: 30, height: 30)
                    Text("Your Bee")
                    Spacer()
                    BatteryLabel(percent: store.status.battery, charging: store.status.charging ?? false, normal: .green)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 15)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Divider().padding(.leading, 62)
            RecordedToday()
                .padding(.horizontal, 18)
                .padding(.vertical, 15)
        }
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
        .shadow(color: .black.opacity(0.04), radius: 10, y: 3)
    }
}

/// Unmute and the key stand out; Mute, the resting choice, stays quieter.
private struct ActionStyle: ViewModifier {
    var prominent: Bool

    func body(content: Content) -> some View {
        if prominent {
            content.buttonStyle(HoneyButtonStyle())
        } else {
            content.buttonStyle(GlassCapsuleStyle())
        }
    }
}

/// After a while without the Bee: the likely reasons, and the fix for the one the app can't fix itself.
/// Waits two minutes, since a charging or busy Bee can refuse for a while and then answer, and forgetting
/// a Bee that would have come back means pairing again, which isn't always easy.
private struct PairAgainHint: View {
    @Environment(BeeStore.self) private var store
    @State private var confirm = false

    var body: some View {
        TimelineView(.periodic(from: store.linkChanged, by: 5)) { context in
            if context.date.timeIntervalSince(store.linkChanged) > 120 || store.needsRepair {
                VStack(spacing: 10) {
                    Text("Still trying. If the Bee is on, charged and nearby but hasn't connected for a few minutes, it may have been paired with another device since. Then pair it with this iPhone again.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Pair Again…") { confirm = true }
                        .font(.footnote.weight(.semibold))
                }
                .padding(.horizontal, 12)
            }
        }
        .confirmationDialog("Pair the Bee again?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Forget and Pair Again", role: .destructive) { Task { await store.forget() } }
        } message: {
            Text(ForgetAdvice.text)
        }
    }
}

/// What to know before forgetting a Bee. Shown wherever the app offers to.
enum ForgetAdvice {
    static let text = "This iPhone forgets the Bee; the audio key and event log are kept. You'll pair it again: press it 5 times (the light flashes blue-green). If the pairing sheet doesn't find it, see Troubleshooting in the app's README: a build that scans for Bees can pair it."
}

/// How much audio today has brought in.
private struct RecordedToday: View {
    @Query private var today: [AudioSegment]

    init() {
        let midnight = Calendar.current.startOfDay(for: .now)
        _today = Query(filter: #Predicate<AudioSegment> { $0.start >= midnight })
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "waveform")
                .font(.body.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: 30)
            Text("Recorded today")
            Spacer()
            Text(Format.duration(today.reduce(0) { $0 + $1.duration })).monospacedDigit().foregroundStyle(.secondary)
        }
    }
}

#Preview {
    HomeView().environment(BeeStore(preview: true))
}
