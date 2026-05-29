import Foundation

#if canImport(FoundationModels)
import FoundationModels
#endif

/// Cleans up a raw transcription so it reads like polished writing rather than
/// a literal voice dump: removes filler words ("um", "uh", "you know"),
/// collapses stutters, and fixes capitalization / punctuation.
///
/// Two strategies, tried in order:
///   1. Apple's on-device **Foundation Models** LLM (macOS 26+, Apple
///      Intelligence hardware). Highest quality, still fully offline & free.
///   2. A deterministic **rule-based** cleaner that always works on any Mac.
///
/// Both run locally — nothing ever leaves the device.
final class TextCleaner {

    /// When false, the LLM path is skipped and only the rule-based cleaner runs.
    var useLLMWhenAvailable = true

    func clean(_ raw: String) async -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        if useLLMWhenAvailable, let polished = await cleanWithFoundationModels(trimmed) {
            return polished
        }
        return Self.ruleBasedClean(trimmed)
    }

    // MARK: - On-device LLM (Foundation Models)

    private func cleanWithFoundationModels(_ text: String) async -> String? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let model = SystemLanguageModel.default
            guard case .available = model.availability else { return nil }

            let instructions = """
            You are a transcription editor. The user dictated text out loud and a \
            speech-to-text engine produced a raw transcript. Rewrite it as clean, \
            well-punctuated prose.

            Rules:
            - Remove filler words and verbal tics (um, uh, er, like, you know, I mean).
            - Remove false starts, repeated words and self-corrections; keep the \
              intended final meaning.
            - Add correct capitalization and punctuation.
            - Do NOT add new ideas, greetings or commentary.
            - Do NOT answer questions in the text; only clean it up.
            - Return ONLY the cleaned text, nothing else.
            """

            do {
                let session = LanguageModelSession(instructions: instructions)
                let response = try await session.respond(to: text)
                let output = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                return output.isEmpty ? nil : output
            } catch {
                // Any failure (model busy, guardrail, etc.) falls back to rules.
                return nil
            }
        }
        #endif
        return nil
    }

    // MARK: - Rule-based fallback

    /// Filler words/phrases removed regardless of surrounding context.
    /// Ordered longest-first so multi-word phrases match before single words.
    private static let fillerPhrases: [String] = [
        "you know", "i mean", "sort of", "kind of", "you see",
        "um", "uh", "erm", "uhh", "umm", "ah", "hmm", "mhm",
        "basically", "literally", "actually", "honestly"
    ]

    static func ruleBasedClean(_ input: String) -> String {
        var text = input

        // 1. Strip filler words/phrases (case-insensitive, whole-word).
        for phrase in fillerPhrases {
            let pattern = "\\b" + NSRegularExpression.escapedPattern(for: phrase) + "\\b"
            text = text.replacingOccurrences(
                of: pattern,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
        }

        // 2. Collapse immediate duplicate words ("the the cat" -> "the cat").
        text = text.replacingOccurrences(
            of: "\\b(\\w+)(\\s+\\1\\b)+",
            with: "$1",
            options: [.regularExpression, .caseInsensitive]
        )

        // 3. Tidy whitespace around punctuation and collapse repeats.
        text = text.replacingOccurrences(of: "\\s+([,.!?;:])", with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\s{2,}", with: " ", options: .regularExpression)
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !text.isEmpty else { return "" }

        // 4. Ensure terminal punctuation.
        if let last = text.last, !".!?".contains(last) {
            text.append(".")
        }

        // 5. Capitalize the first letter of each sentence and the pronoun "I".
        text = capitalizeSentences(text)
        text = text.replacingOccurrences(
            of: "\\bi\\b",
            with: "I",
            options: [.regularExpression]
        )

        return text
    }

    /// Uppercases the first alphabetic character after sentence-ending punctuation.
    private static func capitalizeSentences(_ text: String) -> String {
        var result = ""
        var capitalizeNext = true

        for character in text {
            if capitalizeNext, character.isLetter {
                result.append(Character(character.uppercased()))
                capitalizeNext = false
            } else {
                result.append(character)
                if ".!?".contains(character) {
                    capitalizeNext = true
                }
            }
        }
        return result
    }
}
