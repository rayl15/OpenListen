import AuthenticationServices
import OpenListenConnectors
import OpenListenLocal
import SwiftUI

/// The assistant's name, which model answers, and connected accounts.
struct AssistantSettingsView: View {
    @Environment(BeeStore.self) private var store
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @State private var claudeKey = ""
    @State private var signingIn = false

    @AppStorage("holdChime") private var holdChime = true
    @AppStorage("holdSpeak") private var holdSpeak = false

    var body: some View {
        @Bindable var assistant = store.assistant
        Form {
            Section {
                Toggle("Hold to talk", isOn: $assistant.holdToTalk)
                Toggle("Chime when it hears you", isOn: $holdChime)
                    .disabled(!assistant.holdToTalk)
                Toggle("Read answers aloud", isOn: $holdSpeak)
                    .disabled(!assistant.holdToTalk)
                TextField("Name", text: $assistant.name)
                    .autocorrectionDisabled()
            } header: {
                Text("Bee button")
            } footer: {
                Text("Hold the Bee's button, say a command, and let go. It runs straight away, even with the phone locked, and the answer shows here or as a notification. The command isn't kept as a conversation. Holding the button mutes the Bee; if it was recording, recording turns back on. A rising chime means it heard you, a low tone that it didn't; on the phone's speaker the chime follows the silent switch. Answers are read aloud only through headphones (AirPods, a car), never on the speaker. The name is what the assistant calls itself.")
            }

            Section {
                Toggle("Run \u{201C}OK \(assistant.name)\u{201D} commands", isOn: $assistant.runSpokenCommands)
                Toggle("Answer when the phone is locked", isOn: $assistant.answerWhenLocked)
                    .disabled(!assistant.runSpokenCommands)
            } header: {
                Text("Say \u{201C}OK \(assistant.name)\u{201D} (experimental)")
            } footer: {
                Text("Hands-free: say \u{201C}OK \(assistant.name)\u{201D}, \u{201C}Okay \(assistant.name)\u{201D} or \u{201C}Hey \(assistant.name)\u{201D}, then your command, while the Bee records. Commands are found when the recording is processed; with this off they wait in the thread with a Run button and never run by themselves. Answering when locked checks every short recording (up to 3 minutes) with Apple Speech as it ends, which uses more battery and can be set off by a TV or someone else saying the name.")
            }

            Section {
                Picker("Model", selection: $assistant.model) {
                    ForEach(AssistantModel.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                switch assistant.model {
                case .apple:
                    EmptyView()
                case .lfm3:
                    LocalModelRow(assistant: assistant)
                case .claude:
                    SecureField("Anthropic API key", text: $claudeKey)
                        .textContentType(.password)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .onSubmit { assistant.claudeKey = claudeKey }
                        .onChange(of: claudeKey) { assistant.claudeKey = $1 }
                    TextField("Model", text: $assistant.claudeModel)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                case .ollama:
                    TextField("Server", text: $assistant.ollamaURL)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    TextField("Model", text: $assistant.ollamaModel)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }
            } header: {
                Text("Model")
            } footer: {
                switch assistant.model {
                case .apple: Text("Runs on this iPhone, nothing leaves it except the Gmail calls themselves. Good for short commands; long email threads are cut to fit its small context.")
                case .lfm3: Text("Liquid AI's open model runs on this iPhone's GPU: nothing leaves it except the Gmail calls themselves. Downloaded once from Hugging Face (keep OpenListen open while it downloads). It works while OpenListen is open; commands heard meanwhile wait in the thread. \(LocalModel.lfm3.license)")
                case .claude: Text("Your command and the emails it reads are sent to Anthropic. The key is kept in this iPhone's Keychain.")
                case .ollama: Text("A model on your own Mac or server, e.g. Ollama with qwen3:8b. Your command and the emails it reads go there and nowhere else. The first request asks for Local Network access.")
                }
            }

            Section {
                if let email = assistant.googleEmail {
                    LabeledContent("Gmail", value: email)
                    Button("Disconnect Gmail", role: .destructive) { assistant.signOutOfGoogle() }
                } else {
                    if !assistant.hasBuiltInGoogleClient {
                        TextField("OAuth client ID", text: $assistant.googleClientID, axis: .vertical)
                            .font(.footnote.monospaced())
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    }
                    Button {
                        Task { await signIn() }
                    } label: {
                        if signingIn { ProgressView() } else { Label("Sign in with Google", systemImage: "envelope") }
                    }
                    .disabled(signingIn || !assistant.googleConfig.isValid)
                }
            } header: {
                Text("Connectors")
            } footer: {
                if assistant.googleEmail == nil, assistant.hasBuiltInGoogleClient {
                    Text("Opens Google's sign-in, where you pick your account. \(assistant.name) can then search and read your mail and save drafts, always asking you before it saves or sends.")
                } else if assistant.googleEmail == nil {
                    Text("Gmail needs your own Google OAuth client (an open-source app can't ship a shared one). In Google Cloud Console: enable the Gmail API, create an OAuth client of type iOS with bundle ID \(Bundle.main.bundleIdentifier ?? "your bundle ID"), and add yourself as a test user. Paste its client ID here. See docs/GMAIL_SETUP.md.")
                } else {
                    Text("\(assistant.name) can search and read your mail and save drafts. Saving a draft or sending always asks you first.")
                }
            }

            if let error = assistant.lastError {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Assistant")
        .onAppear { claudeKey = assistant.claudeKey }
    }

    private func signIn() async {
        guard let request = store.assistant.googleSignInRequest() else { return }
        signingIn = true
        defer { signingIn = false }
        do {
            let callback = try await webAuthenticationSession.authenticate(
                using: request.url, callback: .customScheme(request.scheme), preferredBrowserSession: .shared, additionalHeaderFields: [:]
            )
            await store.assistant.finishGoogleSignIn(callback: callback, verifier: request.verifier, state: request.state)
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // Closed the sheet.
        } catch {
            store.assistant.lastError = error.localizedDescription
        }
    }
}

/// Download, progress and delete for the open model.
private struct LocalModelRow: View {
    let assistant: AssistantStore
    private let model = LocalModel.lfm3

    var body: some View {
        if assistant.localModelInstalled {
            LabeledContent("Downloaded", value: model.totalBytes.formatted(.byteCount(style: .file)))
            Button("Delete Model", role: .destructive) { assistant.deleteLocalModel() }
        } else if let progress = assistant.downloadProgress {
            ProgressView(value: progress) {
                Text("Downloading \(progress.formatted(.percent.precision(.fractionLength(0))))")
            }
            Button("Cancel Download", role: .cancel) { assistant.cancelLocalModelDownload() }
        } else {
            Button("Download \(model.displayName) (\(model.totalBytes.formatted(.byteCount(style: .file))))") {
                assistant.downloadLocalModel()
            }
        }
        Link("License", destination: model.licenseURL)
    }
}
