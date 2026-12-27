import Foundation
import Observation
import OpenListenAgent
import OpenListenAI
import OpenListenConnectors
import OpenListenLocal
import OpenListenMemory
import SwiftData

/// Which model answers commands.
enum AssistantModel: String, CaseIterable, Identifiable {
    case apple, lfm3, claude, ollama
    var id: String { rawValue }
    var title: String {
        switch self {
        case .apple: "Apple Intelligence (on this iPhone)"
        case .lfm3: "LFM3 1.7B (open model, on this iPhone)"
        case .claude: "Claude (Anthropic API)"
        case .ollama: "Ollama / LM Studio (your network)"
        }
    }
}

/// "OK Vision": finds commands in what the Bee heard (or what you type), runs them through the agent
/// with your connectors, and keeps the thread. Anything that writes outside OpenListen (a Gmail draft)
/// shows up as a card and waits for your yes.
@MainActor
@Observable
final class AssistantStore {
    // MARK: settings

    var name: String { didSet { UserDefaults.standard.set(name, forKey: "assistantName") } }
    var model: AssistantModel { didSet { UserDefaults.standard.set(model.rawValue, forKey: "assistantModel") } }
    var claudeModel: String { didSet { UserDefaults.standard.set(claudeModel, forKey: "claudeModel") } }
    var ollamaURL: String { didSet { UserDefaults.standard.set(ollamaURL, forKey: "ollamaURL") } }
    var ollamaModel: String { didSet { UserDefaults.standard.set(ollamaModel, forKey: "ollamaModel") } }
    var googleClientID: String { didSet { UserDefaults.standard.set(googleClientID, forKey: "googleClientID") } }
    /// Run commands found in recordings automatically (otherwise they wait with a Run button).
    var runSpokenCommands: Bool { didSet { UserDefaults.standard.set(runSpokenCommands, forKey: "runSpokenCommands") } }
    /// Commands said while the phone is locked are answered right away, by notification.
    var answerWhenLocked: Bool { didSet { UserDefaults.standard.set(answerWhenLocked, forKey: "answerWhenLocked") } }
    /// Hold the Bee's button and speak: the words run as a command at once (see `HoldToTalk`).
    var holdToTalk: Bool { didSet { UserDefaults.standard.set(holdToTalk, forKey: "holdToTalk") } }

    var claudeKey: String {
        get { SecretStore.string("anthropic.key") ?? "" }
        set { SecretStore.setString(newValue, for: "anthropic.key") }
    }

    // MARK: state

    private(set) var googleEmail: String?
    /// Cards waiting for your yes, for the tab badge.
    private(set) var pendingCount = 0
    private(set) var status: String?
    private(set) var isRunning = false
    var lastError: String?
    /// The open model's weights are on the phone.
    private(set) var localModelInstalled = LocalModelStorage.isInstalled(.lfm3)
    /// 0...1 while the open model downloads.
    private(set) var downloadProgress: Double?

    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored let memory: MemoryStore?
    @ObservationIgnored private var queue: Task<Void, Never>?
    @ObservationIgnored private var waiting: [UUID: CheckedContinuation<ConfirmationDecision, Never>] = [:]
    @ObservationIgnored private var history: [ChatMessage] = []
    @ObservationIgnored private var download: Task<Void, Never>?
    /// Every command task since the app last went to the background, so they can all be stopped.
    @ObservationIgnored private var chain: [Task<Void, Never>] = []
    /// Lets a spoken command arrive while the app is open but not on this tab.
    @ObservationIgnored var isAppActive: () -> Bool = { true }
    /// The command running now was said holding the Bee's button.
    @ObservationIgnored private var held = false
    /// Writes a line to the event log.
    @ObservationIgnored var note: (String) -> Void = { _ in }
    /// Shows an answer or a draft as a notification, for commands answered while the app isn't on screen.
    @ObservationIgnored var notify: (AssistantNotice) -> Void = { _ in }

    init(context: ModelContext) {
        self.context = context
        let defaults = UserDefaults.standard
        name = defaults.string(forKey: "assistantName") ?? "Vision"
        model = defaults.string(forKey: "assistantModel").flatMap(AssistantModel.init(rawValue:)) ?? .apple
        claudeModel = defaults.string(forKey: "claudeModel") ?? "claude-sonnet-5-6"
        ollamaURL = defaults.string(forKey: "ollamaURL") ?? "http://my-mac.local:11434"
        ollamaModel = defaults.string(forKey: "ollamaModel") ?? "qwen3:8b"
        googleClientID = defaults.string(forKey: "googleClientID") ?? ""
        // "OK Vision" is experimental and off for new installs: holding the Bee's button is the main way to
        // ask. An install that already used the Bee keeps its old behaviour (both on) until changed.
        let wakeDefault = defaults.object(forKey: "captureWanted") != nil
        // Saved now, so the choice doesn't flip later once the Bee has been used.
        for key in ["runSpokenCommands", "answerWhenLocked"] where defaults.object(forKey: key) == nil {
            defaults.set(wakeDefault, forKey: key)
        }
        runSpokenCommands = defaults.bool(forKey: "runSpokenCommands")
        answerWhenLocked = defaults.bool(forKey: "answerWhenLocked")
        holdToTalk = defaults.object(forKey: "holdToTalk") as? Bool ?? true
        let url = URL.applicationSupportDirectory.appending(path: "memory.sqlite")
        memory = try? MemoryStore(url: url)
        googleEmail = Self.loadGoogleTokens()?.email
        expireStaleCards()
    }

    var wakePhrases: WakePhraseDetector { WakePhraseDetector(name: name) }

    // MARK: commands

    /// Commands said in a recording ("OK Vision, ..."), run once per conversation.
    func handleTranscript(of conversation: Conversation) {
        let id = conversation.id
        let already = (try? context.fetchCount(FetchDescriptor<AssistantMessage>(predicate: #Predicate { $0.conversationID == id }))) ?? 0
        guard already == 0 else { return }
        // Commands already answered while the phone was locked, from the recording this came from.
        let locked = CommandSource.lockedPhone.rawValue
        let from = conversation.start.addingTimeInterval(-Self.lockedRecordingLimit - 60)
        let to = conversation.end
        let answered = (try? context.fetch(FetchDescriptor<AssistantMessage>(predicate: #Predicate {
            $0.sourceRaw == locked && $0.conversationID == nil && $0.date >= from && $0.date <= to
        }))) ?? []
        if !answered.isEmpty {
            for message in answered { message.conversationID = id }
            try? context.save()
            return
        }
        let text = conversation.lines.sorted { $0.index < $1.index }.map(\.text).joined(separator: " ")
        for found in wakePhrases.detectAll(in: text) {
            // Someone who keeps talking after the command shouldn't send the whole conversation along.
            let command = found.command.split(separator: " ").prefix(60).joined(separator: " ")
            let offset = conversation.start
            if runSpokenCommands && isAppActive() {
                submit(command, source: .transcript, conversationID: id, at: offset)
            } else {
                let message = AssistantMessage(role: .user, text: command, status: .queued, source: CommandSource.transcript.rawValue,
                                               conversationID: id, date: offset)
                context.insert(message)
                try? context.save()
            }
        }
    }

    /// Runs a command after any already running.
    func submit(_ command: String, source: CommandSource, conversationID: UUID? = nil, at date: Date = .now) {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let message = AssistantMessage(role: .user, text: trimmed, status: .queued, source: source.rawValue, conversationID: conversationID, date: date)
        context.insert(message)
        try? context.save()
        enqueue(message)
    }

    /// Longest recording transcribed for commands while locked: a command is a short recording, and
    /// the work has to fit in the background time iOS gives.
    static let lockedRecordingLimit: TimeInterval = 180

    /// A command heard while the phone is locked (see `LockedListener`). Runs now, on a model that works
    /// in the background; the answer, or a draft to approve, arrives as a notification.
    func runLocked(_ command: String, recordedAt date: Date) {
        let trimmed = command.split(separator: " ").prefix(60).joined(separator: " ")
        guard !trimmed.isEmpty else { return }
        let message = AssistantMessage(role: .user, text: trimmed, status: .queued, source: CommandSource.lockedPhone.rawValue, date: date)
        context.insert(message)
        try? context.save()
        enqueue(message)
    }

    /// Words said while holding the Bee's button (see `HoldToTalk`). Runs now: the answer shows in the
    /// thread, or arrives as a notification when the app isn't on screen.
    func runHeld(_ command: String, recordedAt date: Date) {
        let trimmed = command.split(separator: " ").prefix(120).joined(separator: " ")
        guard !trimmed.isEmpty else { return }
        let message = AssistantMessage(role: .user, text: trimmed, status: .queued, source: CommandSource.buttonHold.rawValue, date: date)
        context.insert(message)
        try? context.save()
        enqueue(message)
    }

    /// Waits until every queued command has finished or is waiting for approval.
    func settled() async {
        while let current = queue {
            await current.value
            if queue == current { return }
        }
    }

    /// A queued command's Run button.
    func run(_ message: AssistantMessage) {
        guard message.status == .queued else { return }
        enqueue(message)
    }

    private func enqueue(_ message: AssistantMessage) {
        let previous = queue
        let task = Task {
            await previous?.value
            await self.perform(message)
        }
        queue = task
        chain.append(task)
    }

    private func perform(_ message: AssistantMessage) async {
        guard !Task.isCancelled else { return } // stays queued, with its Run button
        message.status = .running
        // Said holding the Bee's button: the answer may be read aloud (see `VoiceFeedback`).
        held = message.sourceRaw == CommandSource.buttonHold.rawValue
        defer {
            if held { VoiceFeedback.clearHeard() }
            held = false
        }
        isRunning = true
        status = "Thinking…"
        defer {
            isRunning = false
            status = nil
            try? context.save()
        }
        let onScreen = isAppActive()
        do {
            let provider = try makeProvider(onScreen: onScreen)
            let tools = await makeTools(for: provider).map { tool in
                ObservedTool(base: tool) { [weak self] name in await self?.setStatus(for: name) } as any AgentTool
            }
            var assistant = Assistant(
                name: name,
                router: ModelRouter(providers: [provider], ceilings: [.assistant: provider.locality]),
                tools: tools,
                confirmations: ChatConfirmations(store: self),
                memory: memory
            )
            if AppleOnDeviceProvider.isAvailable, let gmail = gmailConnector(for: provider) {
                // Router first, for every model: Apple's model sorts the command in one constrained call, code
                // fetches exactly the email(s), and the chosen model only writes the answer or the reply.
                // Small models plan tool chains poorly (LFM3 once took 8 calls, 41 s, for "is my last email
                // important?"); anything the router doesn't recognise still goes to the agent.
                let recipes = GmailRecipes(gmail: gmail, writer: provider, confirmations: ChatConfirmations(store: self))
                assistant.recipe = { command in try await recipes.run(try await AppleIntentRouter().route(command)) }
            }
            // Earlier exchanges sent along. The agent also drops the oldest when the prompt gets too
            // big for the model; Apple's model is small enough that more than the last one rarely fits.
            let keep = provider is AppleOnDeviceProvider ? 2 : 12
            let started = ContinuousClock.now
            let result = try await assistant.handle(message.text, from: CommandSource(rawValue: message.sourceRaw ?? "") ?? .app,
                                                    history: Array(history.suffix(keep)))
            history = result.transcript.filter { $0.role == .user || ($0.role == .assistant && $0.toolCalls.isEmpty) }
            note(Self.timing(model: provider.displayName, seconds: (ContinuousClock.now - started) / .seconds(1), result: result))
            message.status = .done
            let steps = Self.steps(result.events)
            context.insert(AssistantMessage(role: .assistant, text: result.answer.isEmpty ? "Done." : result.answer,
                                            detail: steps.isEmpty ? nil : steps, conversationID: message.conversationID))
            if !isAppActive() { notify(.answer(name: name, text: result.answer.isEmpty ? "Done." : result.answer)) }
            if held { VoiceFeedback.shared.speak(result.answer.isEmpty ? "Done." : result.answer) }
        } catch is CancellationError {
            message.status = .queued
        } catch {
            message.status = .done
            let text = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            context.insert(AssistantMessage(role: .error, text: text, conversationID: message.conversationID))
            if !isAppActive() { notify(.answer(name: name, text: "Couldn't do that: \(text)")) }
            if held { VoiceFeedback.shared.speak("Sorry, I couldn't do that.") }
        }
    }

    private func setStatus(for tool: String) {
        status = switch tool {
        case "gmail_search": "Searching Gmail…"
        case "gmail_latest": "Reading your latest email…"
        case "gmail_read": "Reading the email…"
        case "gmail_draft_reply": "Saving the draft…"
        case "gmail_send_draft": "Sending…"
        case "search_memory": "Searching your memory…"
        case "remember": "Saving to memory…"
        default: "Working…"
        }
    }

    static func timing(model: String, seconds: Double, result: AgentResult) -> String {
        let tools = result.events.filter { if case .usedTool = $0 { true } else { false } }.count
        var line = "Vision answered in \(seconds.formatted(.number.precision(.fractionLength(1)))) s with \(model): "
            + "\(tools) tool call\(tools == 1 ? "" : "s")"
        if result.promptTokens > 0 { line += ", prompt up to ~\(result.promptTokens.formatted()) tokens" } else { line += " (fixed steps)" }
        if result.droppedExchanges > 0 { line += ", left out \(result.droppedExchanges) earlier exchange\(result.droppedExchanges == 1 ? "" : "s")" }
        if result.shortenedResults > 0 { line += ", shortened \(result.shortenedResults) result\(result.shortenedResults == 1 ? "" : "s") to fit" }
        return line
    }

    static func steps(_ events: [AgentEvent]) -> String {
        events.compactMap { event -> String? in
            switch event {
            case let .usedTool(name, arguments, _):
                switch name {
                case "gmail_search": "Searched Gmail: \(arguments["query"]?.string ?? "")"
                case "gmail_latest": (arguments["query"]?.string).flatMap { $0.isEmpty ? nil : "Read the latest email \($0)" } ?? "Read your latest email"
                case "gmail_read": "Read an email"
                case "gmail_draft_reply": "Saved a draft in Gmail"
                case "gmail_send_draft": "Sent the email"
                case "search_memory": "Searched memory: \(arguments["query"]?.string ?? "")"
                case "remember": "Saved to memory"
                default: "Used \(name)"
                }
            case let .toolFailed(name, error): "\(name) failed: \(error)"
            case let .declined(preview, _): "You declined: \(preview.title)"
            default: nil
            }
        }.joined(separator: "\n")
    }

    // MARK: memory

    /// A summarized conversation goes into the memory the assistant searches ("what did Priya say about…").
    func remember(_ conversation: Conversation) {
        guard let memory, !conversation.lines.isEmpty else { return }
        let lines = conversation.lines.sorted { $0.index < $1.index }
        let names = conversation.speakerNames
        var text = conversation.summary.map { "Summary: \($0)\n\n" } ?? ""
        text += lines.map { "\(names[$0.speaker] ?? $0.speaker): \($0.text)" }.joined(separator: "\n")
        let entry = Memory(kind: .conversation, title: conversation.title ?? "Conversation", text: text,
                           occurredAt: conversation.start, sourceID: conversation.id.uuidString,
                           people: Array(Set(names.values)).sorted(), tags: conversation.topics)
        Task {
            try? await memory.delete(sourceID: entry.sourceID ?? "")
            try? await memory.save(entry)
        }
    }

    // MARK: confirmations

    /// Called by the agent before a write: posts a card and waits for Approve, Edit or Decline.
    func ask(_ preview: ActionPreview) async -> ConfirmationDecision {
        let card = AssistantMessage(role: .action, text: preview.title, detail: preview.detail, status: .pending,
                                    toolName: preview.toolName, argumentsJSON: preview.arguments.jsonString)
        context.insert(card)
        try? context.save()
        if !isAppActive() { notify(.draft(cardID: card.id, title: preview.title, body: editableText(of: card))) }
        if held { VoiceFeedback.shared.speak("I've drafted it. Approve it on your phone.") }
        status = "Waiting for you"
        pendingCount = waiting.count + 1
        return await withCheckedContinuation { continuation in
            waiting[card.id] = continuation
        }
    }

    func approve(_ card: AssistantMessage) {
        resolve(card, .approve, status: .approved)
    }

    /// Approve with your changes to the draft text.
    func approve(_ card: AssistantMessage, editedText: String) {
        guard var arguments = card.argumentsJSON.flatMap({ try? JSONValue.parse($0) })?.object else { return approve(card) }
        let key = arguments["body"] != nil ? "body" : arguments["text"] != nil ? "text" : "body"
        arguments[key] = .string(editedText)
        card.detail = Self.replacingBody(in: card.detail ?? "", with: editedText)
        resolve(card, .approveEdited(.object(arguments)), status: .edited)
    }

    func decline(_ card: AssistantMessage) {
        resolve(card, .reject(reason: nil), status: .declined)
    }

    private func resolve(_ card: AssistantMessage, _ decision: ConfirmationDecision, status: AssistantMessage.Status) {
        guard let continuation = waiting.removeValue(forKey: card.id) else { return }
        pendingCount = waiting.count
        card.status = status
        try? context.save()
        self.status = "Working…"
        continuation.resume(returning: decision)
    }

    /// The draft text of a card, for the editor: the arguments' body, else the preview below the headers.
    func editableText(of card: AssistantMessage) -> String {
        if let arguments = card.argumentsJSON.flatMap({ try? JSONValue.parse($0) }),
           let body = arguments["body"]?.string ?? arguments["text"]?.string {
            return body
        }
        return card.detail ?? ""
    }

    static func replacingBody(in detail: String, with body: String) -> String {
        guard let range = detail.range(of: "\n\n") else { return body }
        return detail[..<range.upperBound] + body
    }

    /// Cards left pending when the app was closed can't be answered any more.
    private func expireStaleCards() {
        let pending = AssistantMessage.Status.pending.rawValue
        let running = AssistantMessage.Status.running.rawValue
        let stale = (try? context.fetch(FetchDescriptor<AssistantMessage>(predicate: #Predicate { $0.statusRaw == pending || $0.statusRaw == running }))) ?? []
        for message in stale { message.status = message.role == .action ? .expired : .queued }
        try? context.save()
    }

    func clearThread() {
        try? context.delete(model: AssistantMessage.self)
        try? context.save()
        history = []
    }

    // MARK: models and tools

    /// The chosen model; off screen, Apple's in place of LFM3, which needs the GPU iOS keeps from background apps.
    private func makeProvider(onScreen: Bool = true) throws -> any LanguageModelProvider {
        switch model {
        case .apple:
            if let reason = AppleOnDeviceProvider.unavailableReason { throw ProviderError.unavailable(reason) }
            return AppleOnDeviceProvider()
        case .lfm3 where !onScreen:
            if let reason = AppleOnDeviceProvider.unavailableReason { throw ProviderError.unavailable(reason) }
            return AppleOnDeviceProvider()
        case .lfm3:
            guard localModelInstalled else { throw ProviderError.unavailable("Download LFM3 in Settings → Assistant first.") }
            return MLXProvider(model: .lfm3)
        case .claude:
            guard !claudeKey.isEmpty else { throw ProviderError.notAllowed("Add your Anthropic API key in Settings → Assistant.") }
            return AnthropicProvider(model: claudeModel, apiKey: claudeKey)
        case .ollama:
            guard let url = URL(string: ollamaURL), url.scheme != nil else { throw ProviderError.notAllowed("Check the Ollama address in Settings → Assistant.") }
            return OpenAICompatibleProvider.ollama(host: url, model: ollamaModel)
        }
    }

    private func makeTools(for provider: any LanguageModelProvider) async -> [any AgentTool] {
        var connectors: [any Connector] = []
        if let memory { connectors.append(MemoryConnector(store: memory)) }
        if let gmail = gmailConnector(for: provider) { connectors.append(gmail) }
        let (tools, failures) = await connectors.allTools()
        if let failure = failures.first { lastError = "\(failure.key): \(failure.value)" }
        return tools
    }

    /// Gmail and a writer for a promise's email. Apple's on-device model writes it, whatever the assistant
    /// uses: the conversation stays on the phone; only the finished draft goes to your Gmail, when you save.
    func promiseDrafting() throws -> (gmail: GmailConnector, drafter: PromiseDrafter) {
        guard let account = googleAccount() else { throw ProviderError.notAllowed("Connect Gmail in Settings → Assistant first.") }
        if let reason = AppleOnDeviceProvider.unavailableReason { throw ProviderError.unavailable(reason) }
        return (GmailConnector(tokens: account, bodyLimit: 1_200), PromiseDrafter(writer: AppleOnDeviceProvider()))
    }

    var gmailConnected: Bool { googleEmail != nil && googleConfig.isValid }

    private func gmailConnector(for provider: any LanguageModelProvider) -> GmailConnector? {
        guard let account = googleAccount() else { return nil }
        return GmailConnector(tokens: account, bodyLimit: provider is AppleOnDeviceProvider ? 1_200 : provider is MLXProvider ? 12_000 : 4_000)
    }

    // MARK: notifications

    /// Approve or Decline from a draft's notification. A card whose command is still waiting resumes it;
    /// one left from before the app was closed runs (or is dropped) on its own.
    func answerFromNotification(cardID: UUID, approve: Bool) async {
        let card = (try? context.fetch(FetchDescriptor<AssistantMessage>(predicate: #Predicate { $0.id == cardID })))?.first
        guard let card, card.role == .action else { return }
        if waiting[card.id] != nil {
            approve ? self.approve(card) : decline(card)
            await settled()
            return
        }
        guard card.status == .pending || card.status == .expired else { return }
        guard approve else {
            card.status = .declined
            try? context.save()
            return
        }
        do {
            guard let name = card.toolName, let arguments = card.argumentsJSON.flatMap({ try? JSONValue.parse($0) }),
                  let gmail = gmailConnector(for: AppleOnDeviceProvider()),
                  let tool = try await gmail.tools().first(where: { $0.spec.name == name }) else {
                throw ToolError("That draft can't be saved any more. Ask again.")
            }
            _ = try await tool.run(arguments)
            card.status = .approved
            let answer = "Saved the draft in Gmail. It hasn't been sent."
            context.insert(AssistantMessage(role: .assistant, text: answer, conversationID: card.conversationID))
            notify(.answer(name: self.name, text: answer))
        } catch {
            let text = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            context.insert(AssistantMessage(role: .error, text: text, conversationID: card.conversationID))
            notify(.answer(name: self.name, text: "Couldn't save the draft: \(text)"))
        }
        try? context.save()
    }

    // MARK: open model

    /// Fetches the open model (about 1 GB) into the app's storage. Keep the app open meanwhile.
    func downloadLocalModel() {
        guard download == nil else { return }
        downloadProgress = 0
        lastError = nil
        download = Task {
            do {
                try await LocalModelStorage.download(.lfm3) { fraction in
                    Task { @MainActor in if self.download != nil { self.downloadProgress = fraction } }
                }
                localModelInstalled = true
            } catch is CancellationError {
            } catch let error as URLError where error.code == .cancelled {
            } catch {
                lastError = error.localizedDescription
            }
            downloadProgress = nil
            download = nil
        }
    }

    func cancelLocalModelDownload() {
        download?.cancel()
    }

    func deleteLocalModel() {
        Task {
            await LocalModelRuntime.shared.unload()
            try? LocalModelStorage.remove(.lfm3)
            localModelInstalled = LocalModelStorage.isInstalled(.lfm3)
        }
    }

    /// iOS doesn't let apps use the GPU in the background: stop a command the open model is working on
    /// and free its memory. The command can be run again from the thread.
    func appBackgrounded() {
        guard model == .lfm3 else { return }
        chain.forEach { $0.cancel() }
        chain = []
        queue = nil
        Task { await LocalModelRuntime.shared.unload() }
    }

    // MARK: Google

    /// A client ID built into the app (build setting `OPENLISTEN_GOOGLE_CLIENT_ID`): then sign-in is one
    /// button, like any app. Without one, Settings asks for your own.
    static let builtInGoogleClientID: String? = {
        let id = (Bundle.main.object(forInfoDictionaryKey: "OLGoogleClientID") as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        return GoogleOAuthConfig(clientID: id).isValid ? id : nil
    }()

    var hasBuiltInGoogleClient: Bool { Self.builtInGoogleClientID != nil }

    var googleConfig: GoogleOAuthConfig { GoogleOAuthConfig(clientID: Self.builtInGoogleClientID ?? googleClientID) }

    private func googleAccount() -> GoogleAccount? {
        guard googleEmail != nil, googleConfig.isValid else { return nil }
        return GoogleAccount(config: googleConfig, load: { Self.loadGoogleTokens() }, save: { Self.saveGoogleTokens($0) })
    }

    nonisolated static func loadGoogleTokens() -> GoogleTokens? {
        SecretStore.data("google.tokens").flatMap { try? JSONDecoder().decode(GoogleTokens.self, from: $0) }
    }

    nonisolated static func saveGoogleTokens(_ tokens: GoogleTokens?) {
        SecretStore.set(tokens.flatMap { try? JSONEncoder().encode($0) }, for: "google.tokens")
    }

    /// Step 1 of sign-in: where to send the browser, and what to check on the way back.
    func googleSignInRequest() -> (url: URL, scheme: String, verifier: String, state: String)? {
        let config = googleConfig
        guard config.isValid else {
            lastError = "That doesn't look like an iOS OAuth client ID (it ends in .apps.googleusercontent.com)."
            return nil
        }
        let verifier = GoogleOAuth.makeVerifier()
        let state = UUID().uuidString
        return (GoogleOAuth.authorizationURL(config, verifier: verifier, state: state), config.redirectScheme, verifier, state)
    }

    /// Step 2: Google sent us back with a code.
    func finishGoogleSignIn(callback: URL, verifier: String, state: String) async {
        do {
            let code = try GoogleOAuth.code(from: callback, state: state)
            var tokens = try await GoogleOAuth.exchange(code: code, verifier: verifier, config: googleConfig)
            Self.saveGoogleTokens(tokens)
            let email = try? await GmailConnector(tokens: StaticToken(tokens.accessToken)).emailAddress()
            tokens.email = email ?? "Google account"
            Self.saveGoogleTokens(tokens)
            googleEmail = tokens.email
            lastError = nil
        } catch {
            lastError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    func signOutOfGoogle() {
        Self.saveGoogleTokens(nil)
        googleEmail = nil
    }
}

/// Bridges the agent's confirmation requests to the chat's cards.
nonisolated struct ChatConfirmations: ConfirmationHandler {
    let store: AssistantStore
    func confirm(_ preview: ActionPreview) async -> ConfirmationDecision {
        await store.ask(preview)
    }
}

/// Reports which tool is running, so the chat can say "Searching Gmail…".
nonisolated struct ObservedTool: AgentTool {
    let base: any AgentTool
    let onStart: @Sendable (String) async -> Void

    var spec: ToolSpec { base.spec }
    var risk: ToolRisk { base.risk }
    func preview(_ arguments: JSONValue) async -> ActionPreview { await base.preview(arguments) }
    func run(_ arguments: JSONValue) async throws -> String {
        await onStart(base.spec.name)
        return try await base.run(arguments)
    }
}

/// What the assistant tells you while the app isn't on screen.
enum AssistantNotice {
    case answer(name: String, text: String)
    /// A draft waiting for Approve or Decline.
    case draft(cardID: UUID, title: String, body: String)
}
