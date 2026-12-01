import Testing
@testable import Smash

@Suite struct OpponentLevelResolverTests {
    @Test func readsLevelFromSavedPlayer() {
        let level = OpponentLevelResolver.level(
            for: [" ravi "],
            in: [(name: "Ravi", level: .intermediate)]
        )
        #expect(level == .intermediate)
    }

    @Test func ignoresCaseAndWhitespace() {
        let level = OpponentLevelResolver.level(
            for: ["ANIL"],
            in: [(name: "  anil ", level: .advanced)]
        )
        #expect(level == .advanced)
    }

    @Test func doublesUsesFirstOpponentWithASavedLevel() {
        let level = OpponentLevelResolver.level(
            for: ["Unknown", "Ravi"],
            in: [
                (name: "Ravi", level: .advanced),
                (name: "Unknown", level: nil),
            ]
        )
        #expect(level == .advanced)
    }

    @Test func keepsLegacyLevelWhenNoSavedPlayerMatches() {
        let level = OpponentLevelResolver.level(
            for: ["Old opponent"],
            in: [(name: "Ravi", level: .advanced)],
            fallback: .beginner
        )
        #expect(level == .beginner)
    }
}
