import Foundation

nonisolated struct SearchResult: Sendable {
    var move: Move?
    var score: Int
    var depth: Int
}

/// Alpha-beta engine tuned for endgames, plus an exhaustive mate solver.
nonisolated final class ChessEngine: @unchecked Sendable {
    static let mateScore = 100_000
    static let infinity = 1_000_000

    private struct TTEntry {
        var key: UInt64 = 0
        var score: Int32 = 0
        var move: UInt16 = 0
        var depth: Int8 = -1
        var flag: UInt8 = 0 // 0 exact, 1 lower, 2 upper
    }

    private var tt: [TTEntry]
    private let ttMask: Int
    private var deadline: UInt64 = .max
    private var stopped = false
    private var nodes = 0
    private var gameHistory: Set<UInt64> = []
    private var path: [UInt64] = []
    private var historyTable = [Int](repeating: 0, count: 64 * 64)

    init(ttBits: Int = 18) {
        tt = Array(repeating: TTEntry(), count: 1 << ttBits)
        ttMask = (1 << ttBits) - 1
    }

    static func isMate(_ score: Int) -> Bool { abs(score) > mateScore - 1000 }

    // MARK: Public search

    /// - Parameter history: hash keys of earlier positions in the game (for repetition detection).
    func search(_ pos: Position, history: [UInt64] = [], maxDepth: Int = 64, timeLimit: Double = 1.0,
                excluding: Set<Move> = []) -> SearchResult {
        deadline = DispatchTime.now().uptimeNanoseconds + UInt64(timeLimit * 1_000_000_000)
        stopped = false
        nodes = 0
        gameHistory = Set(history)
        path = []
        var rootMoves = pos.legalMoves().filter { !excluding.contains($0) }
        guard !rootMoves.isEmpty else {
            return SearchResult(move: nil, score: pos.inCheck ? -Self.mateScore : 0, depth: 0)
        }
        var best = SearchResult(move: rootMoves[0], score: -Self.infinity, depth: 0)
        if rootMoves.count == 1 && maxDepth < 64 {
            // Still search to get a score, but it is cheap.
        }
        let rootKey = pos.hashKey
        for depth in 1...maxDepth {
            var alpha = -Self.infinity
            let beta = Self.infinity
            var iterBest: Move?
            var iterScore = -Self.infinity
            var scored: [(Move, Int)] = []
            path = [rootKey]
            for m in rootMoves {
                let child = pos.making(m)
                var score: Int
                if iterBest == nil {
                    score = -negamax(child, depth - 1, -beta, -alpha, 1)
                } else {
                    score = -negamax(child, depth - 1, -alpha - 1, -alpha, 1)
                    if score > alpha && !stopped {
                        score = -negamax(child, depth - 1, -beta, -alpha, 1)
                    }
                }
                if stopped { break }
                scored.append((m, score))
                if score > iterScore {
                    iterScore = score
                    iterBest = m
                }
                if score > alpha { alpha = score }
            }
            if stopped {
                // Use partial result only if it found something better than the previous best move.
                if let m = iterBest, iterScore > best.score, depth > 1 {
                    best = SearchResult(move: m, score: iterScore, depth: depth - 1)
                }
                break
            }
            if let m = iterBest {
                best = SearchResult(move: m, score: iterScore, depth: depth)
            }
            // Order root moves by score for the next iteration.
            scored.sort { $0.1 > $1.1 }
            rootMoves = scored.map { $0.0 }
            if Self.isMate(iterScore) && depth > (Self.mateScore - abs(iterScore)) + 1 { break }
            if rootMoves.count == 1 && depth >= 4 { break }
        }
        return best
    }

    // MARK: Negamax

    private func negamax(_ pos: Position, _ depthIn: Int, _ alphaIn: Int, _ betaIn: Int, _ ply: Int) -> Int {
        nodes += 1
        if nodes & 2047 == 0 && DispatchTime.now().uptimeNanoseconds > deadline { stopped = true }
        if stopped { return 0 }

        let key = pos.hashKey
        if pos.halfmove >= 100 { return 0 }
        if gameHistory.contains(key) { return 0 }
        let lookback = min(pos.halfmove, path.count)
        if lookback >= 2 {
            var i = path.count - 2
            while i >= path.count - lookback {
                if path[i] == key { return 0 }
                i -= 2
            }
        }
        if pos.insufficientMaterial { return 0 }

        var alpha = alphaIn
        var beta = betaIn
        // Mate distance pruning
        alpha = max(alpha, -Self.mateScore + ply)
        beta = min(beta, Self.mateScore - ply - 1)
        if alpha >= beta { return alpha }

        let inCheck = pos.inCheck
        var depth = depthIn
        if inCheck && ply < 60 { depth += 1 }
        if depth <= 0 || ply >= 90 { return quiesce(pos, alpha, beta, ply, 0) }

        let slot = Int(truncatingIfNeeded: key) & ttMask
        let entry = tt[slot]
        var ttMove: Move?
        if entry.key == key {
            ttMove = Move(packed: entry.move)
            if Int(entry.depth) >= depth {
                var s = Int(entry.score)
                if s > Self.mateScore - 1000 { s -= ply } else if s < -Self.mateScore + 1000 { s += ply }
                switch entry.flag {
                case 0: return s
                case 1: alpha = max(alpha, s)
                default: beta = min(beta, s)
                }
                if alpha >= beta { return s }
            }
        }

        var moves = pos.legalMoves()
        if moves.isEmpty { return inCheck ? -Self.mateScore + ply : 0 }
        orderMoves(&moves, pos, ttMove)

        path.append(key)
        defer { path.removeLast() }

        var best = -Self.infinity
        var bestMove: Move?
        let origAlpha = alpha
        for (i, m) in moves.enumerated() {
            let child = pos.making(m)
            var score: Int
            if i == 0 {
                score = -negamax(child, depth - 1, -beta, -alpha, ply + 1)
            } else {
                // Late move reduction for quiet moves
                var reduction = 0
                if depth >= 3 && i >= 4 && !inCheck && !pos.isCapture(m) && m.promotion == nil && !child.inCheck {
                    reduction = 1
                }
                score = -negamax(child, depth - 1 - reduction, -alpha - 1, -alpha, ply + 1)
                if score > alpha && !stopped {
                    score = -negamax(child, depth - 1, -beta, -alpha, ply + 1)
                }
            }
            if stopped { return 0 }
            if score > best {
                best = score
                bestMove = m
            }
            if score > alpha { alpha = score }
            if alpha >= beta {
                if !pos.isCapture(m) { historyTable[m.from * 64 + m.to] += depth * depth }
                break
            }
        }

        var stored = best
        if stored > Self.mateScore - 1000 { stored += ply } else if stored < -Self.mateScore + 1000 { stored -= ply }
        let flag: UInt8 = best <= origAlpha ? 2 : (best >= beta ? 1 : 0)
        if entry.key != key || Int(entry.depth) <= depth {
            tt[slot] = TTEntry(key: key, score: Int32(stored), move: bestMove?.packed ?? 0, depth: Int8(min(depth, 120)), flag: flag)
        }
        return best
    }

    private func quiesce(_ pos: Position, _ alphaIn: Int, _ beta: Int, _ ply: Int, _ qdepth: Int) -> Int {
        nodes += 1
        if nodes & 2047 == 0 && DispatchTime.now().uptimeNanoseconds > deadline { stopped = true }
        if stopped { return 0 }
        var alpha = alphaIn
        let stand = Self.evaluate(pos)
        if stand >= beta { return stand }
        if stand > alpha { alpha = stand }
        if qdepth > 8 { return stand }
        var moves = pos.legalMoves(capturesOnly: true)
        orderMoves(&moves, pos, nil)
        for m in moves {
            let child = pos.making(m)
            let score = -quiesce(child, -beta, -alpha, ply + 1, qdepth + 1)
            if stopped { return 0 }
            if score >= beta { return score }
            if score > alpha { alpha = score }
        }
        return alpha
    }

    private func orderMoves(_ moves: inout [Move], _ pos: Position, _ ttMove: Move?) {
        var keyed: [(Move, Int)] = moves.map { m in
            var s = 0
            if let t = ttMove, t == m { s = 10_000_000 }
            let victim = abs(pos.board[m.to])
            if victim != 0 {
                s += 1_000_000 + Int(victim) * 100 - Int(abs(pos.board[m.from]))
            }
            if let p = m.promotion { s += 900_000 + Int(p.rawValue) * 1000 }
            s += historyTable[m.from * 64 + m.to]
            return (m, s)
        }
        keyed.sort { $0.1 > $1.1 }
        moves = keyed.map { $0.0 }
    }

    // MARK: Evaluation

    private static let passedBonus = [0, 10, 18, 35, 60, 100, 160, 0]
    private static let advanceBonus = [0, 0, 4, 8, 14, 22, 32, 0]

    private static func centerDistance(_ sq: Int) -> Int {
        let f = sq & 7, r = sq >> 3
        let df = f < 4 ? 3 - f : f - 4
        let dr = r < 4 ? 3 - r : r - 4
        return df + dr // 0...6
    }

    /// Static evaluation from the side to move's perspective.
    static func evaluate(_ pos: Position) -> Int {
        let b = pos.board
        var score = 0
        var npm = [0, 0]           // non-pawn material
        var pawnsCount = [0, 0]
        var bishops = [0, 0]
        var knights = [0, 0]
        var bishopLight = [false, false]
        var whitePawns: [Int] = []
        var blackPawns: [Int] = []

        for sq in 0..<64 {
            let c = b[sq]
            if c == 0 { continue }
            let s = c > 0 ? 0 : 1
            let k = Int(c < 0 ? -c : c)
            let sign = s == 0 ? 1 : -1
            switch k {
            case 1:
                pawnsCount[s] += 1
                if s == 0 { whitePawns.append(sq) } else { blackPawns.append(sq) }
                score += 100 * sign
            case 2:
                npm[s] += 320; knights[s] += 1
                score += (320 - 4 * centerDistance(sq)) * sign
            case 3:
                npm[s] += 330; bishops[s] += 1
                bishopLight[s] = Square.isLight(sq)
                score += (330 - 2 * centerDistance(sq)) * sign
            case 4:
                npm[s] += 500
                score += 500 * sign
            case 5:
                npm[s] += 900
                score += 900 * sign
            default:
                break
            }
        }

        // Pawn structure: advancement and passed pawns
        for sq in whitePawns {
            let f = sq & 7, r = sq >> 3
            var passed = true
            for bp in blackPawns where abs((bp & 7) - f) <= 1 && (bp >> 3) > r { passed = false; break }
            var v = advanceBonus[r]
            if passed {
                v += passedBonus[r]
                // King proximity to passed pawn's queening path
                let stop = min(sq + 8, 63)
                v += 4 * Square.distance(pos.blackKing, stop) - 2 * Square.distance(pos.whiteKing, stop)
                if npm[1] == 0 {
                    // Rule of the square
                    let promo = 56 + f
                    let movesToPromote = 7 - r - (r == 1 ? 1 : 0)
                    let kd = Square.distance(pos.blackKing, promo) - (pos.side == .black ? 1 : 0)
                    if kd > movesToPromote { v += 600 }
                }
            }
            score += v
        }
        for sq in blackPawns {
            let f = sq & 7, r = sq >> 3
            var passed = true
            for wp in whitePawns where abs((wp & 7) - f) <= 1 && (wp >> 3) < r { passed = false; break }
            let rel = 7 - r
            var v = advanceBonus[rel]
            if passed {
                v += passedBonus[rel]
                let stop = max(sq - 8, 0)
                v += 4 * Square.distance(pos.whiteKing, stop) - 2 * Square.distance(pos.blackKing, stop)
                if npm[0] == 0 {
                    let promo = f
                    let movesToPromote = r - (r == 6 ? 1 : 0)
                    let kd = Square.distance(pos.whiteKing, promo) - (pos.side == .white ? 1 : 0)
                    if kd > movesToPromote { v += 600 }
                }
            }
            score -= v
        }

        if bishops[0] >= 2 { score += 30 }
        if bishops[1] >= 2 { score -= 30 }

        // King activity (endgame)
        score += 3 * (6 - centerDistance(pos.whiteKing)) - 3 * (6 - centerDistance(pos.blackKing))

        // Mop-up: drive the lone king to the edge
        let diff = (npm[0] + pawnsCount[0] * 100) - (npm[1] + pawnsCount[1] * 100)
        if abs(diff) >= 300 {
            let strong = diff > 0 ? 0 : 1
            let weak = 1 - strong
            if pawnsCount[weak] == 0 && npm[strong] >= 500 || (npm[weak] == 0 && npm[strong] >= 620) {
                let wk = weak == 0 ? pos.whiteKing : pos.blackKing
                let sk = strong == 0 ? pos.whiteKing : pos.blackKing
                var mop = 12 * centerDistance(wk) + 6 * (14 - manhattan(wk, sk))
                if knights[strong] == 1 && bishops[strong] == 1 && npm[strong] == 650 {
                    // Bishop + knight: drive to a corner of the bishop's colour
                    let corners = bishopLight[strong] ? [7, 56] : [0, 63]
                    let cd = corners.map { Square.distance(wk, $0) + manhattan(wk, $0) }.min()!
                    mop += 20 * (14 - cd)
                }
                score += strong == 0 ? mop : -mop
            }
        }

        // Drawish material: a side without pawns needs more than a minor piece to win.
        if score > 0 && pawnsCount[0] == 0 && npm[0] < 500 { score /= 16 }
        if score < 0 && pawnsCount[1] == 0 && npm[1] < 500 { score /= 16 }
        // Two knights vs bare king cannot force mate.
        if score > 0 && pawnsCount[0] == 0 && npm[0] == 640 && knights[0] == 2 && npm[1] + pawnsCount[1] == 0 { score /= 16 }
        if score < 0 && pawnsCount[1] == 0 && npm[1] == 640 && knights[1] == 2 && npm[0] + pawnsCount[0] == 0 { score /= 16 }

        // Wrong-coloured bishop with rook pawn(s): draw if the defending king reaches the corner.
        for strong in 0..<2 where npm[strong] == 330 && bishops[strong] == 1 && pawnsCount[strong] > 0 && npm[1 - strong] == 0 {
            let pawns = strong == 0 ? whitePawns : blackPawns
            let files = Set(pawns.map { $0 & 7 })
            guard files.count == 1, let file = files.first, file == 0 || file == 7 else { continue }
            let promo = strong == 0 ? 56 + file : file
            let weakKing = strong == 0 ? pos.blackKing : pos.whiteKing
            if bishopLight[strong] != Square.isLight(promo) && Square.distance(weakKing, promo) <= 1 {
                score /= 16
            }
        }

        return pos.side == .white ? score : -score
    }

    private static func manhattan(_ a: Int, _ b: Int) -> Int {
        abs((a & 7) - (b & 7)) + abs((a >> 3) - (b >> 3))
    }

    // MARK: Mate solver

    private var mateCache: [UInt64: Bool] = [:]

    /// Returns true if the side to move can force mate within `n` of its own moves.
    func canMate(_ pos: Position, in n: Int) -> Bool {
        guard n >= 1 else { return false }
        let cacheKey = pos.hashKey &+ UInt64(n) &* 0x9E37_79B9_7F4A_7C15
        if let c = mateCache[cacheKey] { return c }
        let result = mateMove(pos, in: n) != nil
        mateCache[cacheKey] = result
        return result
    }

    /// A move that forces mate within `n` moves, if any.
    func mateMove(_ pos: Position, in n: Int) -> Move? {
        let moves = orderedForMate(pos)
        for m in moves {
            let child = pos.making(m)
            if n == 1 {
                if child.inCheck && !child.hasLegalMove() { return m }
                continue
            }
            if defenderLoses(child, in: n - 1) { return m }
        }
        return nil
    }

    /// All mating first moves (used by the verifier to judge uniqueness).
    func allMateMoves(_ pos: Position, in n: Int) -> [Move] {
        pos.legalMoves().filter { m in
            let child = pos.making(m)
            if child.inCheck && !child.hasLegalMove() { return true }
            return n > 1 && defenderLoses(child, in: n - 1)
        }
    }

    /// Defender to move: true if every reply allows mate within `n`.
    func defenderLoses(_ pos: Position, in n: Int) -> Bool {
        let replies = pos.legalMoves()
        if replies.isEmpty { return pos.inCheck }
        if pos.insufficientMaterial { return false }
        for r in replies where !canMate(pos.making(r), in: n) { return false }
        return true
    }

    /// Shortest forced mate (in attacker moves) up to `limit`, or nil.
    func mateDistance(_ pos: Position, limit: Int) -> Int? {
        for k in 1...max(1, limit) where canMate(pos, in: k) { return k }
        return nil
    }

    private func orderedForMate(_ pos: Position) -> [Move] {
        let moves = pos.legalMoves()
        var keyed = moves.map { m -> (Move, Int) in
            let child = pos.making(m)
            var s = 0
            if child.inCheck { s += 1000 }
            if pos.isCapture(m) { s += 100 }
            if m.promotion == .queen { s += 50 }
            // Fewer replies first
            s -= child.legalMoves().count
            return (m, s)
        }
        keyed.sort { $0.1 > $1.1 }
        return keyed.map { $0.0 }
    }
}
