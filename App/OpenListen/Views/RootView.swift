import BeePipeline
import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(BeeStore.self) private var store
    @Query(filter: #Predicate<TodoItem> { $0.stateRaw == "inbox" }) private var inbox: [TodoItem]
    /// Debug builds open on the tab named in `OL_TAB` (for screenshots in the simulator).
    @State private var tab = ProcessInfo.processInfo.environment["OL_TAB"] ?? "bee"

    var body: some View {
        @Bindable var store = store
        Group {
            if store.known == nil {
                OnboardingView()
            } else {
                TabView(selection: $tab) {
                    Tab("Bee", systemImage: "circle.circle", value: "bee") { HomeView() }
                    Tab("Conversations", systemImage: "text.bubble", value: "conversations") { ConversationsView() }
                    Tab(store.assistant.name, systemImage: "sparkles", value: "assistant") { AssistantView() }
                        .badge(store.assistant.pendingCount)
                    Tab("To-dos", systemImage: "checklist", value: "todos") { TodosView() }
                        .badge(inbox.count)
                    Tab("Settings", systemImage: "gearshape", value: "settings") { SettingsView() }
                }
            }
        }
        .tint(.honey)
        .animation(.default, value: store.known == nil)
        .alert(item: $store.alert) { alert in
            Alert(title: Text(alert.title), message: Text(alert.message))
        }
        .sheet(isPresented: $store.showKeyImport) {
            NavigationStack { KeyView(isSheet: true) }
        }
    }
}

#Preview {
    RootView().environment(BeeStore(preview: true))
}
