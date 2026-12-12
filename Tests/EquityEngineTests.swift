import Foundation

func assertTrue(_ condition: Bool, _ message: String, file: String = #file, line: Int = #line) {
    if !condition {
        fputs("FAIL [\(file):\(line)] \(message)\n", stderr)
        exit(1)
    }
}

func assertApprox(_ actual: Double, _ expected: Double, tolerance: Double, _ message: String, file: String = #file, line: Int = #line) {
    if abs(actual - expected) > tolerance {
        fputs("FAIL [\(file):\(line)] \(message): expected \(expected) ± \(tolerance), got \(actual)\n", stderr)
        exit(1)
    }
}

func c(_ rank: CardRank, _ suit: CardSuit) -> PlayingCard {
    PlayingCard(rank: rank, suit: suit)
}

func score(_ cards: [PlayingCard]) -> UInt32 {
    HoldemEquityEngine.evaluate7Cards(
        cards[0].id, cards[1].id, cards[2].id, cards[3].id, cards[4].id, cards[5].id, cards[6].id
    )
}

func testHandRankingHierarchy() {
    let royalFlush = score([c(.ace, .spades), c(.king, .spades), c(.queen, .spades), c(.jack, .spades), c(.ten, .spades), c(.two, .hearts), c(.three, .clubs)])
    let steelWheel = score([c(.ace, .hearts), c(.two, .hearts), c(.three, .hearts), c(.four, .hearts), c(.five, .hearts), c(.king, .clubs), c(.queen, .diamonds)])
    let quads = score([c(.ace, .spades), c(.ace, .hearts), c(.ace, .clubs), c(.ace, .diamonds), c(.king, .spades), c(.two, .hearts), c(.three, .clubs)])
    let fullHouseTwoTrips = score([c(.king, .spades), c(.king, .hearts), c(.king, .clubs), c(.queen, .spades), c(.queen, .hearts), c(.queen, .diamonds), c(.two, .clubs)])
    let fullHouseStandard = score([c(.queen, .spades), c(.queen, .hearts), c(.queen, .clubs), c(.ace, .spades), c(.ace, .hearts), c(.two, .diamonds), c(.three, .clubs)])
    let flush = score([c(.ace, .clubs), c(.jack, .clubs), c(.nine, .clubs), c(.five, .clubs), c(.two, .clubs), c(.king, .hearts), c(.queen, .diamonds)])
    let broadwayStraight = score([c(.ace, .spades), c(.king, .hearts), c(.queen, .clubs), c(.jack, .diamonds), c(.ten, .spades), c(.two, .hearts), c(.two, .clubs)])
    let wheelStraight = score([c(.ace, .spades), c(.two, .hearts), c(.three, .clubs), c(.four, .diamonds), c(.five, .spades), c(.king, .hearts), c(.nine, .clubs)])
    let trips = score([c(.ten, .spades), c(.ten, .hearts), c(.ten, .clubs), c(.ace, .diamonds), c(.king, .spades), c(.four, .hearts), c(.two, .clubs)])
    let twoPair = score([c(.ace, .spades), c(.ace, .hearts), c(.king, .clubs), c(.king, .diamonds), c(.queen, .spades), c(.five, .hearts), c(.five, .clubs)])
    let onePair = score([c(.ace, .spades), c(.ace, .hearts), c(.king, .clubs), c(.queen, .diamonds), c(.jack, .spades), c(.three, .hearts), c(.two, .clubs)])
    let highCard = score([c(.ace, .spades), c(.king, .hearts), c(.queen, .clubs), c(.jack, .diamonds), c(.nine, .spades), c(.four, .hearts), c(.two, .clubs)])

    assertTrue(royalFlush > steelWheel, "Royal flush beats steel wheel")
    assertTrue(steelWheel > quads, "Steel wheel beats quads")
    assertTrue(quads > fullHouseTwoTrips, "Quads beats full house")
    assertTrue(fullHouseTwoTrips > fullHouseStandard, "KKKQQ beats QQQAA")
    assertTrue(fullHouseStandard > flush, "Full house beats flush")
    assertTrue(flush > broadwayStraight, "Flush beats broadway straight")
    assertTrue(broadwayStraight > wheelStraight, "Broadway straight beats wheel")
    assertTrue(wheelStraight > trips, "Wheel straight beats trips")
    assertTrue(trips > twoPair, "Trips beats two pair")
    assertTrue(twoPair > onePair, "Two pair beats one pair")
    assertTrue(onePair > highCard, "One pair beats high card")

    // Tiebreaker checks
    let quadsAceKicker = score([c(.ten, .spades), c(.ten, .hearts), c(.ten, .clubs), c(.ten, .diamonds), c(.ace, .spades), c(.two, .hearts), c(.three, .clubs)])
    let quadsKingKicker = score([c(.ten, .spades), c(.ten, .hearts), c(.ten, .clubs), c(.ten, .diamonds), c(.king, .spades), c(.queen, .hearts), c(.jack, .clubs)])
    assertTrue(quadsAceKicker > quadsKingKicker, "Quads Ace kicker beats King kicker")

    let twoPairBetterKicker = score([c(.ace, .spades), c(.ace, .hearts), c(.king, .clubs), c(.king, .diamonds), c(.jack, .spades), c(.three, .hearts), c(.two, .clubs)])
    let twoPairWorseKicker = score([c(.ace, .clubs), c(.ace, .diamonds), c(.king, .spades), c(.king, .hearts), c(.ten, .spades), c(.nine, .hearts), c(.eight, .clubs)])
    assertTrue(twoPairBetterKicker > twoPairWorseKicker, "Two pair Jack kicker beats Ten kicker")
}

func testExactTurnRiverFlopAndPreflopEquities() {
    // 1. River exact split (playing the board Royal Flush)
    let boardRoyal = [c(.ace, .spades), c(.king, .spades), c(.queen, .spades), c(.jack, .spades), c(.ten, .spades)]
    let splitRes = HoldemEquityEngine.calculate(
        p1: [c(.two, .hearts), c(.three, .clubs)],
        p2: [c(.seven, .diamonds), c(.eight, .clubs)],
        board: boardRoyal
    )!
    assertTrue(splitRes.isExact && splitRes.samples == 1, "River is exact 1 sample")
    assertApprox(splitRes.tieRate, 1.0, tolerance: 0.0001, "Board royal flush is 100% tie")
    assertApprox(splitRes.p1Equity, 0.5, tolerance: 0.0001, "Split pot gives 50% equity")

    // 2. Turn exact (44 runouts): AA vs KK on dry 2c 7d 9s Jc -> KK only has 2 outs (Kc, Kd)
    let turnBoard = [c(.two, .clubs), c(.seven, .diamonds), c(.nine, .spades), c(.jack, .clubs)]
    let turnRes = HoldemEquityEngine.calculate(
        p1: [c(.ace, .hearts), c(.ace, .spades)],
        p2: [c(.king, .hearts), c(.king, .spades)],
        board: turnBoard
    )!
    assertTrue(turnRes.isExact && turnRes.samples == 44, "Turn enumerates exact 44 cards")
    assertApprox(turnRes.p2WinRate, 2.0 / 44.0, tolerance: 0.0001, "KK has exact 2/44 outs on turn")
    assertApprox(turnRes.p1WinRate, 42.0 / 44.0, tolerance: 0.0001, "AA wins exact 42/44 on turn")

    // 3. Flop exact (990 runouts): As Kh vs Qd Jd on Kd 8d 2c (top pair vs flush draw + gutshot)
    let flopBoard = [c(.king, .diamonds), c(.eight, .diamonds), c(.two, .clubs)]
    let flopRes = HoldemEquityEngine.calculate(
        p1: [c(.ace, .spades), c(.king, .hearts)],
        p2: [c(.queen, .diamonds), c(.jack, .diamonds)],
        board: flopBoard
    )!
    assertTrue(flopRes.isExact && flopRes.samples == 990, "Flop enumerates exact 990 runouts")
    assertApprox(flopRes.p1Equity + flopRes.p2Equity, 1.0, tolerance: 0.0001, "Equities sum to 1.0")
    assertTrue(flopRes.p1Equity > 0.55 && flopRes.p1Equity < 0.72, "Top pair top kicker ahead of flush draw on flop")

    // 4. Preflop Monte Carlo: As Ah vs Ks Kd (~81.9% vs ~18.1%)
    let preflopAAvsKK = HoldemEquityEngine.calculate(
        p1: [c(.ace, .spades), c(.ace, .hearts)],
        p2: [c(.king, .spades), c(.king, .diamonds)],
        board: [],
        monteCarloIterations: 40_000,
        seed: 42
    )!
    assertTrue(!preflopAAvsKK.isExact && preflopAAvsKK.samples == 40_000, "Preflop uses 40k MC")
    assertApprox(preflopAAvsKK.p1Equity, 0.819, tolerance: 0.015, "AA vs KK preflop equity ~81.9%")
    assertApprox(preflopAAvsKK.p2Equity, 0.181, tolerance: 0.015, "KK vs AA preflop equity ~18.1%")

    // 5. Preflop identical hands: As Kh vs Ad Kc (~50% / ~50% with >90% tie)
    let preflopMirror = HoldemEquityEngine.calculate(
        p1: [c(.ace, .spades), c(.king, .hearts)],
        p2: [c(.ace, .diamonds), c(.king, .clubs)],
        board: [],
        monteCarloIterations: 30_000,
        seed: 99
    )!
    assertApprox(preflopMirror.p1Equity, 0.5, tolerance: 0.015, "Mirror AKo equity ~50%")
    assertTrue(preflopMirror.tieRate > 0.90, "Mirror AKo tie rate > 90%")

    // 6. Duplicate card rejected
    let dup = HoldemEquityEngine.calculate(
        p1: [c(.ace, .spades), c(.king, .hearts)],
        p2: [c(.ace, .spades), c(.queen, .clubs)],
        board: []
    )
    assertTrue(dup == nil, "Duplicate cards return nil")
}

@main
struct EquityEngineTestsMain {
    static func main() {
        testHandRankingHierarchy()
        testExactTurnRiverFlopAndPreflopEquities()
        print("All Hold'em equity engine tests passed!")
    }
}
