import SwiftUI

struct BoardPiece: Identifiable, Equatable {
    let id: Int
    var piece: Piece
    var square: Int
}

struct MoveRecord: Identifiable, Equatable {
    let id = UUID()
    let san: String
    let side: Side
    let number: Int
}

enum SessionState: Equatable {
    case playing
    case thinking
    case success(String)
    case failed(String)
}

@Observable
final class PuzzleSession {
    let puzzle: Puzzle
    let userSide: Side

    private(set) var position: Position
    private(set) var pieces: [BoardPiece] = []
    private(set) var moves: [MoveRecord] = []
    private(set) var lastMove: Move?
    private(set) var state: SessionState = .playing
    private(set) var message: String = ""
    private(set) var hint: Move?
    private(set) var userMoveCount = 0

    var selected: Int?
    var pendingPromotion: Move?

    private(set) var usedHint = false
    private(set) var usedUndo = false

    private struct Snapshot {
        let position: Position
        let pieces: [BoardPiece]
        let moves: [MoveRecord]
        let lastMove: Move?
        let userMoveCount: Int
    }

    private var snapshots: [Snapshot] = []
    private var hashes: [UInt64] = []
    private var nextPieceID = 0
    private var generation = 0
    private var baselineEngineScore: Int?

    init(puzzle: Puzzle) {
        self.puzzle = puzzle
        self.position = puzzle.position
        self.userSide = puzzle.position.side
        reset()
        usedHint = false
        usedUndo = false
    }

    // MARK: Derived

    var legalTargets: [Int] {
        guard let s = selected, state == .playing else { return [] }
        return position.legalMoves().filter { $0.from == s }.map(\.to)
    }

    var checkSquare: Int? {
        position.inCheck ? position.kingSquare(position.side) : nil
    }

    var isFinished: Bool {
        switch state {
        case .success, .failed: return true
        default: return false
        }
    }

    var isSolved: Bool {
        if case .success = state { return true }
        return false
    }

    var canUndo: Bool { !snapshots.isEmpty && state != .thinking }

    var earnedStars: Int {
        if usedHint { return 1 }
        if usedUndo { return 2 }
        return 3
    }

    var progressText: String {
        switch puzzle.goal {
        case .mate(let n): return "第 \(min(userMoveCount + (isFinished ? 0 : 1), n)) / \(n) 步"
        case .draw(let n): return "已坚持 \(userMoveCount) / \(n) 回合"
        default: return userMoveCount == 0 ? "开始" : "已走 \(userMoveCount) 步"
        }
    }

    // MARK: Lifecycle

    func reset() {
        generation += 1
        position = puzzle.position
        pieces = []
        nextPieceID = 0
        for sq in 0..<64 {
            if let p = position.piece(at: sq) {
                pieces.append(BoardPiece(id: nextPieceID, piece: p, square: sq))
                nextPieceID += 1
            }
        }
        moves = []
        lastMove = nil
        snapshots = []
        hashes = [position.hashKey]
        userMoveCount = 0
        selected = nil
        pendingPromotion = nil
        hint = nil
        baselineEngineScore = nil
        state = .playing
        message = "轮到你走棋"
    }

    func restart() {
        if !moves.isEmpty || isFinished { usedUndo = true }
        withAnimation(.easeInOut(duration: 0.3)) { reset() }
    }

    /// Takes back the last user move (and the opponent's reply).
    func undo() {
        guard canUndo else { return }
        generation += 1
        usedUndo = true
        // Find the most recent snapshot taken before a user move.
        while let snap = snapshots.popLast() {
            hashes.removeLast()
            if snap.position.side == userSide {
                withAnimation(.easeInOut(duration: 0.25)) {
                    position = snap.position
                    pieces = snap.pieces
                    moves = snap.moves
                    lastMove = snap.lastMove
                    userMoveCount = snap.userMoveCount
                }
                break
            }
        }
        selected = nil
        hint = nil
        pendingPromotion = nil
        state = .playing
        message = "已悔棋，再想想"
    }

    // MARK: Input

    func tap(square: Int) {
        guard state == .playing, position.side == userSide else { return }
        if let from = selected {
            if from == square { selected = nil; return }
            let candidates = position.legalMoves().filter { $0.from == from && $0.to == square }
            if !candidates.isEmpty {
                if candidates.count > 1 {
                    pendingPromotion = Move(from, square, promotion: .queen)
                } else {
                    play(candidates[0])
                }
                return
            }
        }
        if let p = position.piece(at: square), p.side == userSide {
            selected = square
        } else {
            selected = nil
        }
    }

    /// Attempt a move by dragging. Returns true if it was accepted.
    @discardableResult
    func drop(from: Int, to: Int) -> Bool {
        guard state == .playing, position.side == userSide else { return false }
        let candidates = position.legalMoves().filter { $0.from == from && $0.to == to }
        guard !candidates.isEmpty else { return false }
        if candidates.count > 1 {
            selected = from
            pendingPromotion = Move(from, to, promotion: .queen)
        } else {
            play(candidates[0], animated: false)
        }
        return true
    }

    func choosePromotion(_ kind: Kind?) {
        guard let pending = pendingPromotion else { return }
        pendingPromotion = nil
        guard let kind else { selected = nil; return }
        play(Move(pending.from, pending.to, promotion: kind))
    }

    func requestHint() {
        guard state == .playing, position.side == userSide else { return }
        usedHint = true
        let pos = position
        let goal = puzzle.goal
        let remaining = remainingMateMoves
        let history = hashes
        let gen = generation
        state = .thinking
        message = "正在思考提示…"
        Task {
            let move = await Task.detached(priority: .userInitiated) { () -> Move? in
                let engine = ChessEngine()
                if case .mate = goal, let m = engine.mateMove(pos, in: remaining) { return m }
                return engine.search(pos, history: history, timeLimit: 1.2).move
            }.value
            guard gen == generation else { return }
            state = .playing
            hint = move
            if let m = move {
                selected = m.from
                message = "提示：\(pos.san(m))"
            } else {
                message = "暂时没有找到提示"
            }
        }
    }

    // MARK: Move application

    private var remainingMateMoves: Int {
        if case .mate(let n) = puzzle.goal { return max(1, n - userMoveCount) }
        return 0
    }

    private func apply(_ m: Move, animated: Bool = true) {
        snapshots.append(Snapshot(position: position, pieces: pieces, moves: moves, lastMove: lastMove, userMoveCount: userMoveCount))
        let san = position.san(m)
        let mover = position.side
        let number = position.fullmove
        let next = position.making(m)
        let update = {
            self.updatePieces(for: m, in: self.position)
            self.position = next
            self.lastMove = m
            self.moves.append(MoveRecord(san: san, side: mover, number: number))
        }
        if animated {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { update() }
        } else {
            update()
        }
        hashes.append(next.hashKey)
        selected = nil
        hint = nil
    }

    private func updatePieces(for m: Move, in pos: Position) {
        let mover = pos.side
        var capturedSquare: Int? = pos.board[m.to] != 0 ? m.to : nil
        if pos.board[m.from] == Kind.pawn.rawValue * mover.sign && m.to == pos.ep {
            capturedSquare = m.to + (mover == .white ? -8 : 8)
        }
        if let c = capturedSquare { pieces.removeAll { $0.square == c } }
        if let idx = pieces.firstIndex(where: { $0.square == m.from }) {
            pieces[idx].square = m.to
            if let promo = m.promotion { pieces[idx].piece = Piece(kind: promo, side: mover) }
            if pieces[idx].piece.kind == .king && abs(m.to - m.from) == 2 {
                let (rf, rt) = m.to > m.from ? (m.from + 3, m.from + 1) : (m.from - 4, m.from - 1)
                if let r = pieces.firstIndex(where: { $0.square == rf }) { pieces[r].square = rt }
            }
        }
    }

    private var repetitionCount: Int {
        guard let last = hashes.last else { return 0 }
        return hashes.filter { $0 == last }.count
    }

    private func currentOutcome() -> GameOutcome? {
        if let o = position.outcome() { return o }
        if repetitionCount >= 3 { return .repetition }
        return nil
    }

    private func play(_ m: Move, animated: Bool = true) {
        let wasPromotion = m.promotion != nil
        apply(m, animated: animated)
        userMoveCount += 1
        let gen = generation

        if let outcome = currentOutcome() {
            finish(with: outcome)
            return
        }

        switch puzzle.goal {
        case .mate(let n):
            if userMoveCount >= n {
                fail("没能在 \(n) 步内将杀。")
                return
            }
            verifyMateThenReply(remaining: n - userMoveCount, gen: gen)
        case .draw(let n):
            if userMoveCount >= n {
                succeed("成功守住了 \(n) 回合！")
                return
            }
            engineReply(gen: gen)
        case .win:
            if position.hasOnlyKing(position.side) && hasMajorPiece(userSide) {
                confirmAdvantage(gen: gen, success: "对方只剩光杆王，胜局已定！")
            } else {
                engineReply(gen: gen)
            }
        case .promote:
            if wasPromotion {
                confirmAdvantage(gen: gen, success: "升变成功，胜局已定！")
            } else {
                engineReply(gen: gen)
            }
        case .checkmate:
            engineReply(gen: gen)
        }
    }

    private func hasMajorPiece(_ side: Side) -> Bool {
        position.board.contains { $0 == Kind.queen.rawValue * side.sign || $0 == Kind.rook.rawValue * side.sign }
    }

    private func finish(with outcome: GameOutcome) {
        switch outcome {
        case .checkmate(let winner):
            if winner == userSide {
                succeed("将杀！干净利落。")
            } else {
                fail("你被将杀了。")
            }
        default:
            if case .draw = puzzle.goal {
                succeed("\(outcome.description)，守和成功！")
            } else {
                fail("\(outcome.description)。")
            }
        }
    }

    private func succeed(_ text: String) {
        state = .success(text)
        message = text
        selected = nil
    }

    private func fail(_ text: String) {
        state = .failed(text)
        message = text
        selected = nil
    }

    // MARK: Engine interaction

    private func verifyMateThenReply(remaining: Int, gen: Int) {
        state = .thinking
        message = "对手思考中…"
        let pos = position
        Task {
            let reply = await Task.detached(priority: .userInitiated) { () -> (ok: Bool, move: Move?) in
                let engine = ChessEngine(ttBits: 10)
                guard engine.defenderLoses(pos, in: remaining) else { return (false, nil) }
                // Defend as stubbornly as possible: pick the reply with the longest mate.
                var best: Move?
                var bestDistance = -1
                for r in pos.legalMoves() {
                    let d = engine.mateDistance(pos.making(r), limit: remaining) ?? (remaining + 1)
                    if d > bestDistance { bestDistance = d; best = r }
                }
                return (true, best)
            }.value
            try? await Task.sleep(for: .milliseconds(250))
            guard gen == generation else { return }
            guard reply.ok else {
                state = .playing
                fail("这步棋无法在规定步数内将杀，悔棋再试试。")
                return
            }
            if let m = reply.move { applyEngineMove(m) }
        }
    }

    private func confirmAdvantage(gen: Int, success: String) {
        state = .thinking
        message = "确认局面…"
        let pos = position
        let history = hashes
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                ChessEngine().search(pos, history: history, timeLimit: 0.5)
            }.value
            guard gen == generation else { return }
            if result.score <= -400 {
                state = .playing
                succeed(success)
            } else {
                // Not yet decisive — keep playing.
                try? await Task.sleep(for: .milliseconds(150))
                guard gen == generation else { return }
                if let m = result.move { applyEngineMove(m, score: result.score) }
            }
        }
    }

    private func engineReply(gen: Int) {
        state = .thinking
        message = "对手思考中…"
        let pos = position
        let history = hashes
        Task {
            let start = ContinuousClock.now
            let result = await Task.detached(priority: .userInitiated) {
                ChessEngine().search(pos, history: history, timeLimit: 0.8)
            }.value
            let elapsed = ContinuousClock.now - start
            if elapsed < .milliseconds(350) { try? await Task.sleep(for: .milliseconds(350) - elapsed) }
            guard gen == generation else { return }
            if let m = result.move { applyEngineMove(m, score: result.score) }
        }
    }

    private func applyEngineMove(_ m: Move, score: Int? = nil) {
        apply(m)
        state = .playing
        if let outcome = currentOutcome() {
            finish(with: outcome)
            return
        }
        if let score {
            if case .draw = puzzle.goal {
                let base = baselineEngineScore ?? score
                if baselineEngineScore == nil { baselineEngineScore = score }
                if ChessEngine.isMate(score) && score > 0 || score >= max(base + 500, 700) {
                    fail("对手已取得决定性优势。")
                    return
                }
            } else if case .mate = puzzle.goal {
                // handled by the solver
            } else if score >= 300 {
                fail("局势逆转，对手占据了优势。")
                return
            }
        }
        message = position.inCheck ? "你被将军了！" : "轮到你走棋"
    }
}
