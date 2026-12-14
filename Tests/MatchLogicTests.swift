import Testing
@testable import Smash

@Suite("Match scoring logic")
struct MatchLogicTests {

    // MARK: Single game

    @Test("Single game: higher points wins")
    func singleGameWin() {
        let outcome = MatchLogic.matchOutcome(
            myGameScores: [21], opponentGameScores: [15], format: .singleGame
        )
        #expect(outcome == .win)
    }

    @Test("Single game: lower points loses")
    func singleGameLoss() {
        let outcome = MatchLogic.matchOutcome(
            myGameScores: [8], opponentGameScores: [15], format: .singleGame
        )
        #expect(outcome == .loss)
    }

    @Test("Continuous: higher points wins regardless of size")
    func continuousWin() {
        let outcome = MatchLogic.matchOutcome(
            myGameScores: [57], opponentGameScores: [41], format: .singleGame
        )
        #expect(outcome == .win)
    }

    // MARK: Best of 3

    @Test("Best of 3: straight games win")
    func bestOf3StraightWin() {
        let outcome = MatchLogic.matchOutcome(
            myGameScores: [21, 21, 0], opponentGameScores: [10, 17, 0], format: .bestOf3
        )
        #expect(outcome == .win)
    }

    @Test("Best of 3: three-game comeback win")
    func bestOf3ComebackWin() {
        let outcome = MatchLogic.matchOutcome(
            myGameScores: [21, 18, 21], opponentGameScores: [15, 21, 19], format: .bestOf3
        )
        #expect(outcome == .win)
    }

    @Test("Best of 3: loss in three")
    func bestOf3Loss() {
        let outcome = MatchLogic.matchOutcome(
            myGameScores: [19, 21, 17], opponentGameScores: [21, 18, 21], format: .bestOf3
        )
        #expect(outcome == .loss)
    }

    @Test("Best of 3: unfinished match falls back to total points")
    func bestOf3UnfinishedFallback() {
        // One game played and won 21-5: games 1-0, points 21-5 → win.
        let outcome = MatchLogic.matchOutcome(
            myGameScores: [21, 0, 0], opponentGameScores: [5, 0, 0], format: .bestOf3
        )
        #expect(outcome == .win)
    }

    @Test("Asymmetric score arrays never trap in either direction")
    func asymmetricScoreArrays() {
        // Mine longer than theirs, and theirs longer than mine. The padded
        // slot is an unplayed 0–0, so both are valid.
        let mineLonger = MatchLogic.invalidGameIndexes(
            myGameScores: [21, 0],
            opponentGameScores: [10],
            format: .bestOf3,
            pointSystem: .points21
        )
        let theirsLonger = MatchLogic.invalidGameIndexes(
            myGameScores: [10],
            opponentGameScores: [21, 0],
            format: .bestOf3,
            pointSystem: .points21
        )
        #expect(mineLonger.isEmpty)
        #expect(theirsLonger.isEmpty)
        #expect(MatchLogic.validationMessage(
            myGameScores: [21, 0],
            opponentGameScores: [10],
            format: .bestOf3,
            pointSystem: .points21
        ) == nil)
        #expect(MatchLogic.validationMessage(
            myGameScores: [10],
            opponentGameScores: [21, 0],
            format: .bestOf3,
            pointSystem: .points21
        ) == nil)

        // The extra game is still validated when it is the illegal one.
        #expect(MatchLogic.invalidGameIndexes(
            myGameScores: [21, 21],
            opponentGameScores: [10, 20],
            format: .bestOf3,
            pointSystem: .points21
        ) == [1])
        #expect(MatchLogic.invalidGameIndexes(
            myGameScores: [21, 20],
            opponentGameScores: [10, 21],
            format: .bestOf3,
            pointSystem: .points21
        ) == [1])
    }

    @Test("Offset score arrays: outcome uses every recorded game")
    func offsetArrayOutcome() {
        // My second game only exists on my side. After alignment it is a
        // 21–0 win, so games are 1–1 and total points (31–21) decide it.
        #expect(MatchLogic.matchOutcome(
            myGameScores: [10, 21],
            opponentGameScores: [21],
            format: .bestOf3
        ) == .win)

        // The mirror case: their second game decides on total points (21–31).
        #expect(MatchLogic.matchOutcome(
            myGameScores: [21],
            opponentGameScores: [10, 21],
            format: .bestOf3
        ) == .loss)
    }

    // MARK: Win rate

    @Test("Win rate: empty history is zero")
    func winRateEmpty() {
        #expect(MatchLogic.winRate(of: []) == 0)
    }

    @Test("Win rate: counts wins over all matches")
    func winRateCounts() {
        let matches = [
            makeMatch(my: [21], opp: [10]),   // win
            makeMatch(my: [12], opp: [21]),   // loss
            makeMatch(my: [21], opp: [19]),   // win
        ]
        #expect(MatchLogic.winRate(of: matches) == 2.0 / 3.0)
    }

    @Test("Win rate: draws count in the denominator")
    func winRateDraws() {
        let matches = [
            makeMatch(my: [21], opp: [10]),   // win
            makeMatch(my: [15], opp: [15]),   // draw
        ]
        #expect(MatchLogic.winRate(of: matches) == 0.5)
    }

    // MARK: Display pairs

    @Test("Display pairs hide trailing unplayed games")
    func displayPairsTrimUnplayedGames() {
        let pairs = MatchLogic.displayGamePairs(
            myGameScores: [21, 21, 0],
            opponentGameScores: [15, 18, 0]
        )
        #expect(pairs.count == 2)
        #expect(pairs[0].mine == 21)
        #expect(pairs[1].theirs == 18)
    }

    @Test("Display pairs keep an interior zero-zero game")
    func displayPairsKeepInteriorGame() {
        let pairs = MatchLogic.displayGamePairs(
            myGameScores: [21, 0, 15],
            opponentGameScores: [15, 0, 12]
        )
        #expect(pairs.count == 3)
    }

    // MARK: Format switching

    @Test("Leaving best of three keeps the games already entered")
    func leavingBestOfThreeKeepsGames() {
        let counts = MatchFormat.gameCounts(
            switchingTo: .singleGame,
            from: .bestOf3,
            gameCount: 3,
            continuousGameCount: 1
        )
        #expect(counts.gameCount == 3)
        #expect(counts.continuousGameCount == 3)
    }

    @Test("Returning to best of three remembers the open-ended game count")
    func returningToBestOfThreeRemembersGames() {
        let counts = MatchFormat.gameCounts(
            switchingTo: .bestOf3,
            from: .singleGame,
            gameCount: 5,
            continuousGameCount: 5
        )
        #expect(counts.gameCount == 3)
        #expect(counts.continuousGameCount == 5)
    }

    // MARK: Helpers

    private func makeMatch(my: [Int], opp: [Int]) -> Match {
        Match(
            opponent: "Test",
            myGameScores: my,
            opponentGameScores: opp
        )
    }
}

@Suite("Score validation")
struct ScoreValidationTests {

    // MARK: 21-point game

    @Test("21-point: 21–20 is not a final score")
    func twentyOneTwentyInvalid() {
        #expect(!MatchLogic.isValidGame(myPoints: 21, opponentPoints: 20, pointSystem: .points21))
    }

    @Test("21-point: 22–20 is a deuce win")
    func twentyTwoTwentyValid() {
        #expect(MatchLogic.isValidGame(myPoints: 22, opponentPoints: 20, pointSystem: .points21))
    }

    @Test("21-point: 30–29 is valid at the cap")
    func capValid() {
        #expect(MatchLogic.isValidGame(myPoints: 30, opponentPoints: 29, pointSystem: .points21))
        #expect(!MatchLogic.isValidGame(myPoints: 30, opponentPoints: 30, pointSystem: .points21))
        #expect(!MatchLogic.isValidGame(myPoints: 31, opponentPoints: 20, pointSystem: .points21))
    }

    @Test("21-point: 29–28 is still one point short of the cap")
    func nearCapInvalid() {
        #expect(!MatchLogic.isValidGame(myPoints: 29, opponentPoints: 28, pointSystem: .points21))
    }

    @Test("21-point: at the cap the loser must be on 28 or 29")
    func twentyOneCapGap() {
        #expect(!MatchLogic.isValidGame(myPoints: 30, opponentPoints: 12, pointSystem: .points21))
        #expect(!MatchLogic.isValidGame(myPoints: 30, opponentPoints: 27, pointSystem: .points21))
        #expect(MatchLogic.isValidGame(myPoints: 30, opponentPoints: 28, pointSystem: .points21))
        #expect(MatchLogic.isValidGame(myPoints: 30, opponentPoints: 29, pointSystem: .points21))
        #expect(!MatchLogic.isValidGame(myPoints: 25, opponentPoints: 12, pointSystem: .points21))
    }

    @Test("Cap errors name the exact score and the required score")
    func capErrorDetails() {
        let message = MatchLogic.validationMessage(
            myGameScores: [30],
            opponentGameScores: [12],
            format: .singleGame,
            pointSystem: .points21,
            gameCount: 1
        )
        #expect(message?.contains("30–12") == true)
        #expect(message?.contains("28 or 29") == true)
    }

    @Test("The same per-game rules apply in continuous and best-of-three formats")
    func rulesApplyToEveryFormat() {
        for format in MatchFormat.allCases {
            let message = MatchLogic.validationMessage(
                myGameScores: [30],
                opponentGameScores: [12],
                format: format,
                pointSystem: .points21,
                gameCount: 1
            )
            #expect(message != nil)
        }
    }

    // MARK: 15-point game

    @Test("15-point: 15–14 invalid, 16–14 valid, 21–20 valid at the cap")
    func fifteenPointRules() {
        #expect(!MatchLogic.isValidGame(myPoints: 15, opponentPoints: 14, pointSystem: .points15))
        #expect(MatchLogic.isValidGame(myPoints: 16, opponentPoints: 14, pointSystem: .points15))
        #expect(MatchLogic.isValidGame(myPoints: 21, opponentPoints: 20, pointSystem: .points15))
        #expect(!MatchLogic.isValidGame(myPoints: 22, opponentPoints: 20, pointSystem: .points15))
    }

    @Test("15-point: at the cap the loser must be on 19 or 20")
    func fifteenCapGap() {
        #expect(!MatchLogic.isValidGame(myPoints: 21, opponentPoints: 12, pointSystem: .points15))
        #expect(MatchLogic.isValidGame(myPoints: 21, opponentPoints: 19, pointSystem: .points15))
        #expect(MatchLogic.isValidGame(myPoints: 21, opponentPoints: 20, pointSystem: .points15))
        #expect(!MatchLogic.isValidGame(myPoints: 18, opponentPoints: 12, pointSystem: .points15))
    }

    // MARK: Continuous and unplayed games

    @Test("Continuous: any score, and 0–0 counts as unplayed")
    func continuousRules() {
        #expect(MatchLogic.isValidGame(myPoints: 57, opponentPoints: 41, pointSystem: .continuous))
        #expect(MatchLogic.isValidGame(myPoints: 3, opponentPoints: 0, pointSystem: .continuous))
        #expect(MatchLogic.isValidGame(myPoints: 0, opponentPoints: 0, pointSystem: .points21))
    }

    @Test("Only fixed point systems offer best-of-three")
    func continuousHasNoBestOfThree() {
        #expect(!PointSystem.continuous.supportsBestOf3)
        #expect(PointSystem.points15.supportsBestOf3)
        #expect(PointSystem.points21.supportsBestOf3)
    }

    @Test("Best of 3: an unplayed third game is allowed")
    func unplayedThirdGame() {
        #expect(MatchLogic.invalidGameIndexes(
            myGameScores: [21, 18, 0],
            opponentGameScores: [15, 21, 0],
            format: .bestOf3,
            pointSystem: .points21
        ).isEmpty)
    }

    @Test("Best of 3: the unfinished game is the one flagged")
    func flagsOnlyBadGame() {
        let indexes = MatchLogic.invalidGameIndexes(
            myGameScores: [21, 21, 0],
            opponentGameScores: [15, 20, 0],
            format: .bestOf3,
            pointSystem: .points21
        )
        #expect(indexes == [1])
        #expect(MatchLogic.validationMessage(
            myGameScores: [21, 21, 0],
            opponentGameScores: [15, 20, 0],
            format: .bestOf3,
            pointSystem: .points21
        )?.contains("Game 2") == true)
    }

    @Test("A match with no scores at all cannot be saved")
    func emptyMatchInvalid() {
        #expect(MatchLogic.validationMessage(
            myGameScores: [0],
            opponentGameScores: [0],
            format: .singleGame,
            pointSystem: .points21
        )?.contains("at least one game") == true)
    }

    @Test("isValid rejects an impossible second game")
    func isValidRejectsImpossibleSecondGame() {
        let bestOfThree = Match(
            opponent: "Test",
            format: .bestOf3,
            myGameScores: [21, 21, 0],
            opponentGameScores: [10, 20, 0]
        )
        #expect(!MatchLogic.isValid(bestOfThree))

        // A variable-length single-game match must use its real game count
        // rather than the format's default of one.
        let variableLength = Match(
            opponent: "Test",
            format: .singleGame,
            myGameScores: [21, 21],
            opponentGameScores: [10, 20]
        )
        #expect(!MatchLogic.isValid(variableLength))
    }

    @Test("isValid rejects matches with completely empty or unplayed scores")
    func isValidRejectsEmptyMatches() {
        #expect(!MatchLogic.isValid(Match(opponent: "Test")))
        #expect(!MatchLogic.isValid(Match(opponent: "Test", format: .singleGame)))
        #expect(!MatchLogic.isValid(Match(
            opponent: "Test",
            myGameScores: [0, 0, 0],
            opponentGameScores: [0, 0, 0]
        )))

        // A played game alongside unplayed slots is still valid.
        #expect(MatchLogic.isValid(Match(
            opponent: "Test",
            myGameScores: [21, 0, 0],
            opponentGameScores: [10, 0, 0]
        )))
    }

    @Test("Beyond-cap and negative scores get accurate reasons")
    func beyondCapAndNegativeMessages() {
        let beyond21 = MatchLogic.validationMessage(
            myGameScores: [31],
            opponentGameScores: [20],
            format: .singleGame,
            pointSystem: .points21,
            gameCount: 1
        )
        #expect(beyond21?.contains("cap") == true)
        #expect(beyond21?.contains("30–20") == false)

        let beyond15 = MatchLogic.validationMessage(
            myGameScores: [22],
            opponentGameScores: [20],
            format: .singleGame,
            pointSystem: .points15,
            gameCount: 1
        )
        #expect(beyond15?.contains("cap") == true)
        #expect(beyond15?.contains("21–20") == false)

        let negative = MatchLogic.validationMessage(
            myGameScores: [-1],
            opponentGameScores: [20],
            format: .singleGame,
            pointSystem: .points21,
            gameCount: 1
        )
        #expect(negative?.contains("negative") == true)
        #expect(negative?.contains("at least 21") == false)
    }
}

@Suite("Score editor slot invariants")
struct ScoreSlotsTests {
    /// A wheel picker traps if it is built for a row whose score slot is
    /// missing. Every transition must leave the arrays at least as long as
    /// the exposed row count.
    private func expectSafe(_ slots: (gameCount: Int, myScores: [Int], opponentScores: [Int])) {
        #expect(slots.gameCount <= slots.myScores.count)
        #expect(slots.gameCount <= slots.opponentScores.count)
        #expect(ScoreSlots.safeRowCount(
            gameCount: slots.gameCount,
            myScores: slots.myScores,
            opponentScores: slots.opponentScores
        ) == slots.gameCount)
    }

    @Test("Adding a game grows both arrays before the row count")
    func addingGame() {
        let slots = ScoreSlots.addingGame(gameCount: 3, myScores: [1, 2, 3], opponentScores: [4, 5, 6])
        #expect(slots.gameCount == 4)
        #expect(slots.myScores == [1, 2, 3, 0])
        #expect(slots.opponentScores == [4, 5, 6, 0])
        expectSafe(slots)
    }

    @Test("Removing a game never leaves a row without a slot")
    func removingGame() {
        let slots = ScoreSlots.removingGame(gameCount: 4, myScores: [1, 2, 3, 0], opponentScores: [4, 5, 6, 0])
        #expect(slots.gameCount == 3)
        #expect(slots.myScores == [1, 2, 3])
        expectSafe(slots)
    }

    @Test("Switching to a longer continuous game list pads first")
    func resizing() {
        let slots = ScoreSlots.resizing(to: 6, myScores: [21, 18, 0], opponentScores: [15, 21, 0])
        #expect(slots.gameCount == 6)
        #expect(slots.myScores == [21, 18, 0, 0, 0, 0])
        expectSafe(slots)
    }

    @Test("Loading a stored match pads short score arrays")
    func loading() {
        let slots = ScoreSlots.loaded(gameCount: 5, myScores: [11], opponentScores: [])
        #expect(slots.gameCount == 5)
        #expect(slots.myScores == [11, 0, 0, 0, 0])
        #expect(slots.opponentScores == [0, 0, 0, 0, 0])
        expectSafe(slots)
    }

    @Test("A stale index outside the arrays is never rendered")
    func staleIndexIsClamped() {
        let rows = ScoreSlots.safeRowCount(gameCount: 5, myScores: [0, 0, 0], opponentScores: [0, 0, 0])
        #expect(rows == 3)
    }

    @Test("Game count stops at twenty")
    func gameLimit() {
        let values = Array(repeating: 0, count: ScoreSlots.maxGames)
        let slots = ScoreSlots.addingGame(gameCount: ScoreSlots.maxGames, myScores: values, opponentScores: values)
        #expect(slots.gameCount == ScoreSlots.maxGames)
        expectSafe(slots)
    }
}

@Suite("Match display")
struct MatchDisplayTests {
    @Test("Singles shows just the opponent")
    func singlesTitle() {
        let match = Match(opponent: "Alice", discipline: .singles)
        #expect(match.matchupTitle == "Me vs Alice")
    }

    @Test("Doubles puts the partner on my side of the net")
    func doublesTitle() {
        let match = Match(opponent: "Alice & Carol", partner: "Bob", discipline: .doubles)
        #expect(match.matchupTitle == "Me & Bob vs Alice & Carol")
    }

    @Test("Doubles without a partner keeps the singles form")
    func doublesWithoutPartner() {
        let match = Match(opponent: "Alice & Carol", discipline: .doubles)
        #expect(match.matchupTitle == "Me vs Alice & Carol")
    }
}
