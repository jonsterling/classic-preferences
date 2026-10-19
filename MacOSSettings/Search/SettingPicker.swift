import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Asks the on-device Apple Intelligence model which of a few candidate settings answers a question.
///
/// The catalog never goes into the prompt (the model's context is ~4K tokens): search narrows it to the top
/// candidates first, and constrained decoding (`anyOf`) means the answer can only be one of their ids or "none".
enum SettingPicker {
    struct Candidate: Sendable {
        let id: String
        let title: String
        /// "Displays › Night Shift"
        let location: String
        let phrasings: [String]
    }

    enum Failure: Error {
        case unavailable
    }

    static let noneID = "none"

    /// Whether the model can be used right now (macOS 26+, Apple silicon, Apple Intelligence on and downloaded).
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26, *) {
            return SystemLanguageModel.default.isAvailable
        }
        #endif
        return false
    }

    /// Loads the model ahead of the first question, e.g. once the user has typed a few words.
    static func prewarm() {
        #if canImport(FoundationModels)
        if #available(macOS 26, *), SystemLanguageModel.default.isAvailable {
            LanguageModelSession(instructions: instructions).prewarm()
        }
        #endif
    }

    /// The chosen candidate's id, or nil if the model found none of them fitting.
    static func pick(question: String, from candidates: [Candidate]) async throws -> String? {
        #if canImport(FoundationModels)
        if #available(macOS 26, *) {
            guard SystemLanguageModel.default.isAvailable else { throw Failure.unavailable }
            let choice = DynamicGenerationSchema(
                name: "SettingChoice",
                properties: [
                    .init(name: "settingID",
                          description: "The id of the setting that best answers the request, or \"none\".",
                          schema: DynamicGenerationSchema(name: "SettingID", anyOf: candidates.map(\.id) + [noneID]))
                ]
            )
            let schema = try GenerationSchema(root: choice, dependencies: [])
            let session = LanguageModelSession(instructions: instructions)
            let response = try await session.respond(to: prompt(question: question, candidates: candidates),
                                                     schema: schema,
                                                     options: GenerationOptions(samplingMode: .greedy))
            let id = try response.content.value(String.self, forProperty: "settingID")
            return id == noneID ? nil : id
        }
        #endif
        throw Failure.unavailable
    }

    private static let instructions = """
        You help people find the right place in the macOS System Preferences app. You get a request, written in any \
        language, and a list of candidate settings. Choose the one setting that lets the person do what they ask \
        for. Answer "none" only if no candidate is related to the request.
        """

    private static func prompt(question: String, candidates: [Candidate]) -> String {
        var lines = ["Request: \(question)", "", "Candidate settings:"]
        for candidate in candidates {
            let examples = candidate.phrasings.prefix(5).joined(separator: "; ")
            lines.append("- id: \(candidate.id) — \(candidate.title) (\(candidate.location)). Used for: \(examples)")
        }
        return lines.joined(separator: "\n")
    }
}
