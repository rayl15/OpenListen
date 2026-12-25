import SwiftUI

/// OpenListen on Apple Watch: a second microphone you start with a tap (or a double tap), plus your
/// to-dos and suggestions. Recordings go to the iPhone and are processed there, like the Bee's.
@main
struct OpenListenWatchApp: App {
    @State private var link = PhoneLink()
    @State private var recorder = Recorder()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(link)
                .environment(recorder)
                .task { link.activate() }
        }
    }
}

struct ContentView: View {
    @Environment(PhoneLink.self) private var link
    /// Debug builds can open on a page (`OL_PAGE`: 0, 1, 2), for simulator screenshots.
    @State private var page = Int(ProcessInfo.processInfo.environment["OL_PAGE"] ?? "") ?? 0

    var body: some View {
        TabView(selection: $page) {
            RecordPage().tag(0)
            TodosPage().tag(1)
            if !link.suggestions.isEmpty {
                CheckPage().tag(2)
            }
        }
        .tabViewStyle(.verticalPage)
    }
}
