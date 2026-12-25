import Foundation

/// The jobs OpenListen gives a model. Each has its own privacy ceiling, so you can, say, keep
/// summaries of everything you hear on the phone but let voice commands use a stronger cloud model.
public enum ModelTask: String, Sendable, Codable, CaseIterable {
    /// Conversation notes, to-dos and the daily digest. Sees everything the Bee heard.
    case summarize
    /// Facts and people for the second brain.
    case remember
    /// Voice commands ("OK Vision, ...") and "Ask my memory".
    case assistant
}

/// Picks a provider for a task: the first in your preference order that is allowed to see the data.
public struct ModelRouter: Sendable {
    public var providers: [any LanguageModelProvider]
    /// How far each task's data may travel. Default: everything stays on the phone.
    public var ceilings: [ModelTask: ModelLocality]

    public init(providers: [any LanguageModelProvider], ceilings: [ModelTask: ModelLocality] = [:]) {
        self.providers = providers
        self.ceilings = ceilings
    }

    public func ceiling(for task: ModelTask) -> ModelLocality {
        ceilings[task] ?? .onDevice
    }

    public func provider(for task: ModelTask) throws -> any LanguageModelProvider {
        let ceiling = ceiling(for: task)
        guard let provider = providers.first(where: { $0.locality <= ceiling }) else {
            throw ProviderError.notAllowed(
                "No model is allowed to handle \(task.rawValue): its privacy setting is “\(ceiling.label)” and none of your models runs there."
            )
        }
        return provider
    }
}
