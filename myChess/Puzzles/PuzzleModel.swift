import SwiftUI

nonisolated enum PuzzleGoal: Hashable, Sendable {
    /// Force checkmate within N of your own moves.
    case mate(Int)
    /// Deliver checkmate (no move limit) — basic mating technique.
    case checkmate
    /// Win: checkmate, or reduce the opponent to a bare king while keeping a queen/rook.
    case win
    /// Promote a pawn while keeping a winning position.
    case promote
    /// Hold the draw for N of your moves (or reach a draw by rule).
    case draw(Int)

    var title: String {
        switch self {
        case .mate(let n): return n == 1 ? "一步将杀" : "\(n)步内将杀"
        case .checkmate: return "将死对方"
        case .win: return "走成胜局"
        case .promote: return "兵升变"
        case .draw(let n): return "守和 \(n) 回合"
        }
    }

    var detail: String {
        switch self {
        case .mate(let n):
            return n == 1 ? "找出直接将杀的一步棋。" : "对手会全力防守，你需要在 \(n) 步之内将杀。"
        case .checkmate:
            return "运用基本杀法，把对方的王逼到边线并将死。"
        case .win:
            return "将死对方，或吃光对方子力、保留后或车即算成功。"
        case .promote:
            return "把兵安全地推到底线升变，并保持必胜局面。"
        case .draw(let n):
            return "你处于劣势。坚持 \(n) 回合不败，或逼和、重复局面即算成功。"
        }
    }
}

nonisolated struct Puzzle: Identifiable, Hashable, Sendable {
    let id: Int
    let chapter: Int
    let title: String
    let fen: String
    let goal: PuzzleGoal
    let tip: String

    var position: Position { Position(fen: fen)! }
    var userSide: Side { position.side }
}

struct Chapter: Identifiable, Hashable {
    let id: Int
    let name: String
    let subtitle: String
    let symbol: String
    let colors: [Color]

    var puzzles: [Puzzle] { PuzzleLibrary.all.filter { $0.chapter == id } }
}

@Observable
final class ProgressStore {
    private static let key = "puzzle.stars.v1"
    private(set) var stars: [Int: Int] = [:]

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode([Int: Int].self, from: data) {
            stars = decoded
        }
    }

    func isSolved(_ id: Int) -> Bool { (stars[id] ?? 0) > 0 }

    func record(_ id: Int, stars newStars: Int) {
        stars[id] = max(stars[id] ?? 0, newStars)
        if let data = try? JSONEncoder().encode(stars) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    func reset() {
        stars = [:]
        UserDefaults.standard.removeObject(forKey: Self.key)
    }

    var solvedCount: Int { stars.values.filter { $0 > 0 }.count }
    var totalStars: Int { stars.values.reduce(0, +) }

    var nextUnsolved: Puzzle? {
        PuzzleLibrary.all.first { !isSolved($0.id) }
    }

    func solved(in chapter: Chapter) -> Int {
        chapter.puzzles.filter { isSolved($0.id) }.count
    }
}
