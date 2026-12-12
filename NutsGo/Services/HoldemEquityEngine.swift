import Foundation

nonisolated enum CardSuit: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case spades = 0
    case hearts = 1
    case clubs = 2
    case diamonds = 3

    var id: Int { rawValue }

    var symbol: String {
        switch self {
        case .spades: return "♠"
        case .hearts: return "♥"
        case .clubs: return "♣"
        case .diamonds: return "♦"
        }
    }
}

nonisolated enum CardRank: Int, CaseIterable, Identifiable, Hashable, Comparable, Sendable {
    case two = 2
    case three = 3
    case four = 4
    case five = 5
    case six = 6
    case seven = 7
    case eight = 8
    case nine = 9
    case ten = 10
    case jack = 11
    case queen = 12
    case king = 13
    case ace = 14

    var id: Int { rawValue }

    /// Display order from Ace down to 2 (matching standard card picker keyboards).
    static let descendingCases: [CardRank] = [
        .ace, .king, .queen, .jack, .ten,
        .nine, .eight, .seven, .six, .five,
        .four, .three, .two
    ]

    var shortLabel: String {
        switch self {
        case .ace: return "A"
        case .king: return "K"
        case .queen: return "Q"
        case .jack: return "J"
        case .ten: return "10"
        default: return "\(rawValue)"
        }
    }

    var zeroBasedIndex: Int { rawValue - 2 }

    static func < (lhs: CardRank, rhs: CardRank) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

nonisolated struct PlayingCard: Identifiable, Hashable, Sendable {
    let rank: CardRank
    let suit: CardSuit

    /// Compact integer ID in `0..<52`: `suit * 13 + (rank - 2)`.
    var id: Int {
        suit.rawValue * 13 + rank.zeroBasedIndex
    }

    init(rank: CardRank, suit: CardSuit) {
        self.rank = rank
        self.suit = suit
    }

    init?(id: Int) {
        guard (0..<52).contains(id),
              let suit = CardSuit(rawValue: id / 13),
              let rank = CardRank(rawValue: (id % 13) + 2) else {
            return nil
        }
        self.rank = rank
        self.suit = suit
    }
}

nonisolated struct HoldemEquityResult: Equatable, Sendable {
    let p1WinRate: Double
    let p2WinRate: Double
    let tieRate: Double
    let p1Equity: Double
    let p2Equity: Double
    let samples: Int
    let isExact: Bool
}

nonisolated enum HoldemEquityEngine {
    // MARK: - Precomputed 13-bit Rank Mask Lookup Tables

    private static let straightHighTable: [UInt8] = {
        var table = [UInt8](repeating: 0, count: 8192)
        for mask in 0..<8192 {
            var found: UInt8 = 0
            // Check A-high (12) down to 6-high (4)
            for high in stride(from: 12, through: 4, by: -1) {
                let pattern = 0b11111 << (high - 4)
                if (mask & pattern) == pattern {
                    found = UInt8(high + 1) // 5..13
                    break
                }
            }
            // Check wheel straight A-2-3-4-5 (bits 12, 3, 2, 1, 0)
            if found == 0 && (mask & 0x100F) == 0x100F {
                found = 4
            }
            table[mask] = found
        }
        return table
    }()

    private static let highestBitTable: [UInt8] = {
        var table = [UInt8](repeating: 0, count: 8192)
        for mask in 1..<8192 {
            table[mask] = UInt8(Int.bitWidth - 1 - mask.leadingZeroBitCount)
        }
        return table
    }()

    private static let top2MaskTable: [UInt16] = makeTopNMaskTable(count: 2)
    private static let top3MaskTable: [UInt16] = makeTopNMaskTable(count: 3)
    private static let top5MaskTable: [UInt16] = makeTopNMaskTable(count: 5)

    private static func makeTopNMaskTable(count: Int) -> [UInt16] {
        var table = [UInt16](repeating: 0, count: 8192)
        for mask in 0..<8192 {
            var remaining = mask
            var result: UInt16 = 0
            var picked = 0
            for bit in stride(from: 12, through: 0, by: -1) {
                let flag = 1 << bit
                if (remaining & flag) != 0 {
                    result |= UInt16(flag)
                    remaining ^= flag
                    picked += 1
                    if picked == count { break }
                }
            }
            table[mask] = result
        }
        return table
    }

    // MARK: - Fast 7-Card Hand Evaluator

    /// Evaluates a 7-card Hold'em hand (card IDs in `0..<52`).
    /// Higher returned `UInt32` strictly beats lower `UInt32`; equal values represent an exact tie.
    static func evaluate7Cards(
        _ c0: Int, _ c1: Int, _ c2: Int, _ c3: Int, _ c4: Int, _ c5: Int, _ c6: Int
    ) -> UInt32 {
        var s0 = 0, s1 = 0, s2 = 0, s3 = 0
        var sc0 = 0, sc1 = 0, sc2 = 0, sc3 = 0
        var m1 = 0, m2 = 0, m3 = 0, m4 = 0

        @inline(__always)
        func addCard(_ card: Int) {
            let suit = card / 13
            let rank = card % 13
            let bit = 1 << rank

            switch suit {
            case 0: s0 |= bit; sc0 += 1
            case 1: s1 |= bit; sc1 += 1
            case 2: s2 |= bit; sc2 += 1
            default: s3 |= bit; sc3 += 1
            }

            m4 |= (m3 & bit)
            m3 |= (m2 & bit)
            m2 |= (m1 & bit)
            m1 |= bit
        }

        addCard(c0)
        addCard(c1)
        addCard(c2)
        addCard(c3)
        addCard(c4)
        addCard(c5)
        addCard(c6)

        // Check flush suit (at most one suit can have >= 5 cards among 7 cards)
        let flushMask: Int
        if sc0 >= 5 { flushMask = s0 }
        else if sc1 >= 5 { flushMask = s1 }
        else if sc2 >= 5 { flushMask = s2 }
        else if sc3 >= 5 { flushMask = s3 }
        else { flushMask = 0 }

        // 8: Straight Flush
        if flushMask != 0 {
            let sfHigh = straightHighTable[flushMask]
            if sfHigh != 0 {
                return (8 << 20) | UInt32(sfHigh)
            }
        }

        // 7: Four of a Kind
        if m4 != 0 {
            let quadRank = UInt32(highestBitTable[m4])
            let kicker = UInt32(highestBitTable[m1 ^ m4])
            return (7 << 20) | (quadRank << 4) | kicker
        }

        let trips = m3
        let pairs = m2 & ~m3

        // 6: Full House
        if trips != 0 {
            let highTrip = Int(highestBitTable[trips])
            let remainingTrips = trips ^ (1 << highTrip)
            if remainingTrips != 0 {
                let secondTrip = UInt32(highestBitTable[remainingTrips])
                return (6 << 20) | (UInt32(highTrip) << 4) | secondTrip
            } else if pairs != 0 {
                let highPair = UInt32(highestBitTable[pairs])
                return (6 << 20) | (UInt32(highTrip) << 4) | highPair
            }
        }

        // 5: Flush
        if flushMask != 0 {
            return (5 << 20) | UInt32(top5MaskTable[flushMask])
        }

        // 4: Straight
        let straightHigh = straightHighTable[m1]
        if straightHigh != 0 {
            return (4 << 20) | UInt32(straightHigh)
        }

        // 3: Three of a Kind
        if trips != 0 {
            let tripRank = UInt32(highestBitTable[trips])
            let kickers = UInt32(top2MaskTable[m1 ^ trips])
            return (3 << 20) | (tripRank << 13) | kickers
        }

        // 2: Two Pair / 1: One Pair
        if pairs != 0 {
            let highPair = Int(highestBitTable[pairs])
            let remainingPairs = pairs ^ (1 << highPair)
            if remainingPairs != 0 {
                let secondPair = Int(highestBitTable[remainingPairs])
                let kickerMask = m1 ^ (1 << highPair) ^ (1 << secondPair)
                let kicker = UInt32(highestBitTable[kickerMask])
                return (2 << 20) | (UInt32(highPair) << 8) | (UInt32(secondPair) << 4) | kicker
            } else {
                let kickers = UInt32(top3MaskTable[m1 ^ pairs])
                return (1 << 20) | (UInt32(highPair) << 13) | kickers
            }
        }

        // 0: High Card
        return UInt32(top5MaskTable[m1])
    }

    // MARK: - 2-Player Equity Calculation

    /// Computes P1 vs P2 Texas Hold'em equity given 2 hole cards per player and 0...5 board cards.
    /// Uses exact enumeration when 2...5 board cards are present, and Monte Carlo simulation for 0...1 board cards.
    static func calculate(
        p1: [PlayingCard],
        p2: [PlayingCard],
        board: [PlayingCard],
        monteCarloIterations: Int = 40_000,
        seed: UInt64? = nil
    ) -> HoldemEquityResult? {
        guard p1.count == 2, p2.count == 2, board.count <= 5 else { return nil }

        var usedMask: UInt64 = 0
        for card in p1 + p2 + board {
            let bit: UInt64 = 1 << UInt64(card.id)
            if (usedMask & bit) != 0 { return nil } // duplicate card
            usedMask |= bit
        }

        let a0 = p1[0].id, a1 = p1[1].id
        let b0 = p2[0].id, b1 = p2[1].id

        var deck: [Int] = []
        deck.reserveCapacity(52 - 4 - board.count)
        for id in 0..<52 {
            if (usedMask & (1 << UInt64(id))) == 0 {
                deck.append(id)
            }
        }

        var p1Wins = 0
        var p2Wins = 0
        var ties = 0

        @inline(__always)
        func tally(_ c0: Int, _ c1: Int, _ c2: Int, _ c3: Int, _ c4: Int) {
            let s1 = evaluate7Cards(a0, a1, c0, c1, c2, c3, c4)
            let s2 = evaluate7Cards(b0, b1, c0, c1, c2, c3, c4)
            if s1 > s2 {
                p1Wins += 1
            } else if s2 > s1 {
                p2Wins += 1
            } else {
                ties += 1
            }
        }

        let n = deck.count
        let isExact: Bool

        switch board.count {
        case 5:
            isExact = true
            tally(board[0].id, board[1].id, board[2].id, board[3].id, board[4].id)

        case 4:
            isExact = true
            let k0 = board[0].id, k1 = board[1].id, k2 = board[2].id, k3 = board[3].id
            for i in 0..<n {
                tally(k0, k1, k2, k3, deck[i])
            }

        case 3:
            isExact = true
            let k0 = board[0].id, k1 = board[1].id, k2 = board[2].id
            for i in 0..<(n - 1) {
                let d0 = deck[i]
                for j in (i + 1)..<n {
                    tally(k0, k1, k2, d0, deck[j])
                }
            }

        case 2:
            isExact = true
            let k0 = board[0].id, k1 = board[1].id
            for i in 0..<(n - 2) {
                let d0 = deck[i]
                for j in (i + 1)..<(n - 1) {
                    let d1 = deck[j]
                    for k in (j + 1)..<n {
                        tally(k0, k1, d0, d1, deck[k])
                    }
                }
            }

        default:
            // 0 or 1 board cards: fast xorshift64* Monte Carlo
            isExact = false
            let needed = 5 - board.count
            let trials = max(1_000, monteCarloIterations)
            var rngState: UInt64 = seed ?? (0x9E37_79B9_7F4A_7C15 ^ UInt64(a0) ^ (UInt64(a1) << 8) ^ (UInt64(b0) << 16) ^ (UInt64(b1) << 24))
            if rngState == 0 { rngState = 0xD1B5_4A32_D192_ED03 }

            @inline(__always)
            func nextRandom(_ upperBound: Int) -> Int {
                rngState ^= rngState >> 12
                rngState ^= rngState << 25
                rngState ^= rngState >> 27
                let val = rngState &* 0x2545_F491_4F6C_DD1D
                return Int(val % UInt64(upperBound))
            }

            var mutableDeck = deck
            let known0 = board.first?.id ?? 0

            for step in 0..<trials {
                if (step & 2047) == 0 && Task.isCancelled {
                    return nil
                }
                // Partial Fisher-Yates for `needed` cards (4 or 5 swaps)
                for pick in 0..<needed {
                    let swapIdx = pick + nextRandom(n - pick)
                    mutableDeck.swapAt(pick, swapIdx)
                }
                if board.isEmpty {
                    tally(mutableDeck[0], mutableDeck[1], mutableDeck[2], mutableDeck[3], mutableDeck[4])
                } else {
                    tally(known0, mutableDeck[0], mutableDeck[1], mutableDeck[2], mutableDeck[3])
                }
            }
        }

        let total = p1Wins + p2Wins + ties
        guard total > 0 else { return nil }

        let totalD = Double(total)
        let p1WinRate = Double(p1Wins) / totalD
        let p2WinRate = Double(p2Wins) / totalD
        let tieRate = Double(ties) / totalD

        return HoldemEquityResult(
            p1WinRate: p1WinRate,
            p2WinRate: p2WinRate,
            tieRate: tieRate,
            p1Equity: p1WinRate + tieRate * 0.5,
            p2Equity: p2WinRate + tieRate * 0.5,
            samples: total,
            isExact: isExact
        )
    }
}
