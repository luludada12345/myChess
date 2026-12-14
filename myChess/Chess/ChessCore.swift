import Foundation

// MARK: - Basic types

nonisolated enum Side: Int, Sendable, Hashable {
    case white = 0, black = 1

    var opposite: Side { self == .white ? .black : .white }
    var sign: Int8 { self == .white ? 1 : -1 }
    var chineseName: String { self == .white ? "白方" : "黑方" }
}

nonisolated enum Kind: Int8, Sendable, Hashable, CaseIterable {
    case pawn = 1, knight, bishop, rook, queen, king

    var value: Int {
        switch self {
        case .pawn: return 100
        case .knight: return 320
        case .bishop: return 330
        case .rook: return 500
        case .queen: return 900
        case .king: return 0
        }
    }

    var letter: String {
        switch self {
        case .pawn: return ""
        case .knight: return "N"
        case .bishop: return "B"
        case .rook: return "R"
        case .queen: return "Q"
        case .king: return "K"
        }
    }
}

nonisolated struct Piece: Hashable, Sendable {
    let kind: Kind
    let side: Side

    init(kind: Kind, side: Side) {
        self.kind = kind
        self.side = side
    }

    init?(code: Int8) {
        guard code != 0, let k = Kind(rawValue: code < 0 ? -code : code) else { return nil }
        kind = k
        side = code > 0 ? .white : .black
    }

    var code: Int8 { kind.rawValue * side.sign }
}

nonisolated struct Move: Hashable, Sendable {
    var from: Int
    var to: Int
    var promotion: Kind?

    init(_ from: Int, _ to: Int, promotion: Kind? = nil) {
        self.from = from
        self.to = to
        self.promotion = promotion
    }

    var uci: String {
        var s = Square.name(from) + Square.name(to)
        if let p = promotion {
            s += ["", "p", "n", "b", "r", "q", "k"][Int(p.rawValue)]
        }
        return s
    }

    /// Compact encoding for the transposition table.
    var packed: UInt16 {
        UInt16(from) | (UInt16(to) << 6) | (UInt16(promotion?.rawValue ?? 0) << 12)
    }

    init?(packed: UInt16) {
        guard packed != 0 else { return nil }
        from = Int(packed & 63)
        to = Int((packed >> 6) & 63)
        let p = Int8((packed >> 12) & 7)
        promotion = p == 0 ? nil : Kind(rawValue: p)
    }
}

nonisolated enum Square {
    static func name(_ sq: Int) -> String {
        let files = Array("abcdefgh")
        return "\(files[sq & 7])\((sq >> 3) + 1)"
    }

    static func parse(_ s: Substring) -> Int? {
        let chars = Array(s)
        guard chars.count == 2,
              let f = "abcdefgh".firstIndex(of: chars[0]),
              let r = chars[1].wholeNumberValue, (1...8).contains(r) else { return nil }
        return (r - 1) * 8 + "abcdefgh".distance(from: "abcdefgh".startIndex, to: f)
    }

    static func file(_ sq: Int) -> Int { sq & 7 }
    static func rank(_ sq: Int) -> Int { sq >> 3 }
    static func isLight(_ sq: Int) -> Bool { ((sq & 7) + (sq >> 3)) % 2 == 1 }

    static func distance(_ a: Int, _ b: Int) -> Int {
        max(abs((a & 7) - (b & 7)), abs((a >> 3) - (b >> 3)))
    }
}

// MARK: - Precomputed tables

nonisolated enum Tables {
    static let knight: [[Int]] = (0..<64).map { sq in
        let f = sq & 7, r = sq >> 3
        let d = [(1, 2), (2, 1), (2, -1), (1, -2), (-1, -2), (-2, -1), (-2, 1), (-1, 2)]
        return d.compactMap { (df, dr) in
            let nf = f + df, nr = r + dr
            return (0..<8).contains(nf) && (0..<8).contains(nr) ? nr * 8 + nf : nil
        }
    }

    static let king: [[Int]] = (0..<64).map { sq in
        let f = sq & 7, r = sq >> 3
        var out: [Int] = []
        for df in -1...1 {
            for dr in -1...1 where df != 0 || dr != 0 {
                let nf = f + df, nr = r + dr
                if (0..<8).contains(nf) && (0..<8).contains(nr) { out.append(nr * 8 + nf) }
            }
        }
        return out
    }

    /// Directions 0-3 orthogonal, 4-7 diagonal.
    static let directions: [(Int, Int)] = [(0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)]

    static let rays: [[[Int]]] = (0..<64).map { sq in
        directions.map { (df, dr) in
            var out: [Int] = []
            var f = (sq & 7) + df, r = (sq >> 3) + dr
            while (0..<8).contains(f) && (0..<8).contains(r) {
                out.append(r * 8 + f)
                f += df
                r += dr
            }
            return out
        }
    }

    static let castleMask: [UInt8] = (0..<64).map { sq in
        switch sq {
        case 0: return ~UInt8(2)
        case 4: return ~UInt8(3)
        case 7: return ~UInt8(1)
        case 56: return ~UInt8(8)
        case 60: return ~UInt8(12)
        case 63: return ~UInt8(4)
        default: return 0xFF
        }
    }

    static let zobrist: [UInt64] = {
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        // 13 piece codes x 64 squares + side + 16 castling + 8 ep files
        return (0..<(13 * 64 + 1 + 16 + 8)).map { _ in next() }
    }()
}

// MARK: - Position

nonisolated enum GameOutcome: Equatable, Sendable {
    case checkmate(winner: Side)
    case stalemate
    case insufficientMaterial
    case fiftyMove
    case repetition

    var isDraw: Bool {
        if case .checkmate = self { return false }
        return true
    }

    var description: String {
        switch self {
        case .checkmate(let w): return "\(w.chineseName)将杀获胜"
        case .stalemate: return "逼和（无子可动）"
        case .insufficientMaterial: return "子力不足，和棋"
        case .fiftyMove: return "50回合规则，和棋"
        case .repetition: return "三次重复局面，和棋"
        }
    }
}

nonisolated struct Position: Sendable, Hashable {
    var board: [Int8] = Array(repeating: 0, count: 64)
    var side: Side = .white
    var castling: UInt8 = 0
    var ep: Int = -1
    var halfmove: Int = 0
    var fullmove: Int = 1
    var whiteKing: Int = -1
    var blackKing: Int = -1

    init() {}

    init?(fen: String) {
        let parts = fen.split(separator: " ")
        guard !parts.isEmpty else { return nil }
        let rows = parts[0].split(separator: "/")
        guard rows.count == 8 else { return nil }
        for (i, row) in rows.enumerated() {
            let rank = 7 - i
            var file = 0
            for ch in row {
                if let n = ch.wholeNumberValue {
                    file += n
                } else {
                    guard file < 8, let code = Position.code(for: ch) else { return nil }
                    board[rank * 8 + file] = code
                    file += 1
                }
            }
            guard file == 8 else { return nil }
        }
        side = parts.count > 1 && parts[1] == "b" ? .black : .white
        if parts.count > 2 {
            for ch in parts[2] {
                switch ch {
                case "K": castling |= 1
                case "Q": castling |= 2
                case "k": castling |= 4
                case "q": castling |= 8
                default: break
                }
            }
        }
        if parts.count > 3, parts[3] != "-" { ep = Square.parse(parts[3]) ?? -1 }
        if parts.count > 4 { halfmove = Int(parts[4]) ?? 0 }
        if parts.count > 5 { fullmove = Int(parts[5]) ?? 1 }
        let wk = board.indices.filter { board[$0] == 6 }
        let bk = board.indices.filter { board[$0] == -6 }
        guard wk.count == 1, bk.count == 1 else { return nil }
        whiteKing = wk[0]
        blackKing = bk[0]
    }

    static func code(for ch: Character) -> Int8? {
        let map: [Character: Int8] = ["P": 1, "N": 2, "B": 3, "R": 4, "Q": 5, "K": 6,
                                      "p": -1, "n": -2, "b": -3, "r": -4, "q": -5, "k": -6]
        return map[ch]
    }

    var fen: String {
        var s = ""
        for rank in stride(from: 7, through: 0, by: -1) {
            var empty = 0
            for file in 0..<8 {
                let c = board[rank * 8 + file]
                if c == 0 {
                    empty += 1
                } else {
                    if empty > 0 { s += "\(empty)"; empty = 0 }
                    let letters = Array("pnbrqk")
                    let l = letters[Int(abs(c)) - 1]
                    s.append(c > 0 ? Character(l.uppercased()) : l)
                }
            }
            if empty > 0 { s += "\(empty)" }
            if rank > 0 { s += "/" }
        }
        s += side == .white ? " w " : " b "
        var c = ""
        if castling & 1 != 0 { c += "K" }
        if castling & 2 != 0 { c += "Q" }
        if castling & 4 != 0 { c += "k" }
        if castling & 8 != 0 { c += "q" }
        s += c.isEmpty ? "-" : c
        s += " " + (ep >= 0 ? Square.name(ep) : "-")
        s += " \(halfmove) \(fullmove)"
        return s
    }

    func piece(at sq: Int) -> Piece? { Piece(code: board[sq]) }

    func kingSquare(_ s: Side) -> Int { s == .white ? whiteKing : blackKing }

    // MARK: Attacks

    func isAttacked(_ sq: Int, by s: Side) -> Bool {
        let sign = s.sign
        let f = sq & 7, r = sq >> 3
        let pr = s == .white ? r - 1 : r + 1
        if pr >= 0 && pr < 8 {
            if f > 0 && board[pr * 8 + f - 1] == sign { return true }
            if f < 7 && board[pr * 8 + f + 1] == sign { return true }
        }
        for t in Tables.knight[sq] where board[t] == 2 * sign { return true }
        for t in Tables.king[sq] where board[t] == 6 * sign { return true }
        let rays = Tables.rays[sq]
        for d in 0..<8 {
            let slider: Int8 = d < 4 ? 4 * sign : 3 * sign
            for t in rays[d] {
                let c = board[t]
                if c == 0 { continue }
                if c == slider || c == 5 * sign { return true }
                break
            }
        }
        return false
    }

    var inCheck: Bool { isAttacked(kingSquare(side), by: side.opposite) }

    // MARK: Move generation

    func pseudoMoves(capturesOnly: Bool = false) -> [Move] {
        var moves: [Move] = []
        moves.reserveCapacity(48)
        let sign = side.sign
        let forward = side == .white ? 8 : -8
        let startRank = side == .white ? 1 : 6
        let promoRank = side == .white ? 7 : 0

        func addPawn(_ from: Int, _ to: Int) {
            if to >> 3 == promoRank {
                for k in [Kind.queen, .knight, .rook, .bishop] { moves.append(Move(from, to, promotion: k)) }
            } else {
                moves.append(Move(from, to))
            }
        }

        for sq in 0..<64 {
            let c = board[sq]
            if c == 0 || (c > 0) != (sign > 0) { continue }
            let kind = c < 0 ? -c : c
            switch kind {
            case 1:
                let f = sq & 7
                let one = sq + forward
                if one >= 0 && one < 64 && board[one] == 0 {
                    if !capturesOnly || one >> 3 == promoRank {
                        addPawn(sq, one)
                    }
                    if !capturesOnly && sq >> 3 == startRank && board[one + forward] == 0 {
                        moves.append(Move(sq, one + forward))
                    }
                }
                for df in [-1, 1] {
                    let nf = f + df
                    guard nf >= 0 && nf < 8 else { continue }
                    let t = one + df
                    guard t >= 0 && t < 64 else { continue }
                    let tc = board[t]
                    if (tc != 0 && (tc > 0) != (sign > 0)) || t == ep {
                        addPawn(sq, t)
                    }
                }
            case 2, 6:
                let table = kind == 2 ? Tables.knight[sq] : Tables.king[sq]
                for t in table {
                    let tc = board[t]
                    if tc == 0 {
                        if !capturesOnly { moves.append(Move(sq, t)) }
                    } else if (tc > 0) != (sign > 0) {
                        moves.append(Move(sq, t))
                    }
                }
                if kind == 6 && !capturesOnly { addCastling(&moves) }
            default:
                let dirs: Range<Int> = kind == 3 ? 4..<8 : (kind == 4 ? 0..<4 : 0..<8)
                let rays = Tables.rays[sq]
                for d in dirs {
                    for t in rays[d] {
                        let tc = board[t]
                        if tc == 0 {
                            if !capturesOnly { moves.append(Move(sq, t)) }
                            continue
                        }
                        if (tc > 0) != (sign > 0) { moves.append(Move(sq, t)) }
                        break
                    }
                }
            }
        }
        return moves
    }

    private func addCastling(_ moves: inout [Move]) {
        let enemy = side.opposite
        if side == .white {
            if castling & 1 != 0, board[4] == 6, board[7] == 4, board[5] == 0, board[6] == 0,
               !isAttacked(4, by: enemy), !isAttacked(5, by: enemy), !isAttacked(6, by: enemy) {
                moves.append(Move(4, 6))
            }
            if castling & 2 != 0, board[4] == 6, board[0] == 4, board[1] == 0, board[2] == 0, board[3] == 0,
               !isAttacked(4, by: enemy), !isAttacked(3, by: enemy), !isAttacked(2, by: enemy) {
                moves.append(Move(4, 2))
            }
        } else {
            if castling & 4 != 0, board[60] == -6, board[63] == -4, board[61] == 0, board[62] == 0,
               !isAttacked(60, by: enemy), !isAttacked(61, by: enemy), !isAttacked(62, by: enemy) {
                moves.append(Move(60, 62))
            }
            if castling & 8 != 0, board[60] == -6, board[56] == -4, board[57] == 0, board[58] == 0, board[59] == 0,
               !isAttacked(60, by: enemy), !isAttacked(59, by: enemy), !isAttacked(58, by: enemy) {
                moves.append(Move(60, 58))
            }
        }
    }

    func legalMoves(capturesOnly: Bool = false) -> [Move] {
        let mover = side
        return pseudoMoves(capturesOnly: capturesOnly).filter { m in
            let p = making(m)
            return !p.isAttacked(p.kingSquare(mover), by: p.side)
        }
    }

    func hasLegalMove() -> Bool {
        let mover = side
        for m in pseudoMoves() {
            let p = making(m)
            if !p.isAttacked(p.kingSquare(mover), by: p.side) { return true }
        }
        return false
    }

    func isCapture(_ m: Move) -> Bool {
        board[m.to] != 0 || (abs(board[m.from]) == 1 && m.to == ep)
    }

    func making(_ m: Move) -> Position {
        var p = self
        let piece = board[m.from]
        let captured = board[m.to]
        let kind = piece < 0 ? -piece : piece
        p.board[m.from] = 0
        p.board[m.to] = m.promotion.map { $0.rawValue * side.sign } ?? piece
        if kind == 1 && m.to == ep {
            p.board[m.to + (side == .white ? -8 : 8)] = 0
        }
        if kind == 6 {
            if side == .white { p.whiteKing = m.to } else { p.blackKing = m.to }
            if abs(m.to - m.from) == 2 {
                switch m.to {
                case 6: p.board[7] = 0; p.board[5] = 4
                case 2: p.board[0] = 0; p.board[3] = 4
                case 62: p.board[63] = 0; p.board[61] = -4
                case 58: p.board[56] = 0; p.board[59] = -4
                default: break
                }
            }
        }
        p.castling &= Tables.castleMask[m.from] & Tables.castleMask[m.to]
        p.ep = -1
        if kind == 1 && abs(m.to - m.from) == 16 { p.ep = (m.from + m.to) / 2 }
        p.halfmove = (kind == 1 || captured != 0) ? 0 : halfmove + 1
        if side == .black { p.fullmove += 1 }
        p.side = side.opposite
        return p
    }

    // MARK: Hashing

    var hashKey: UInt64 {
        var h: UInt64 = 0
        let z = Tables.zobrist
        for sq in 0..<64 where board[sq] != 0 {
            h ^= z[(Int(board[sq]) + 6) * 64 + sq]
        }
        if side == .black { h ^= z[13 * 64] }
        h ^= z[13 * 64 + 1 + Int(castling & 15)]
        if ep >= 0 {
            // Only relevant when a capture is actually possible.
            let capturer = side.sign
            let f = ep & 7
            let r = side == .white ? 4 : 3
            if (f > 0 && board[r * 8 + f - 1] == capturer) || (f < 7 && board[r * 8 + f + 1] == capturer) {
                h ^= z[13 * 64 + 17 + f]
            }
        }
        return h
    }

    // MARK: Status

    var insufficientMaterial: Bool {
        var minors = 0
        var bishopColors = Set<Bool>()
        var knights = 0
        for sq in 0..<64 {
            let c = abs(board[sq])
            switch c {
            case 1, 4, 5: return false
            case 2: minors += 1; knights += 1
            case 3: minors += 1; bishopColors.insert(Square.isLight(sq))
            default: break
            }
        }
        if minors <= 1 { return true }
        if knights == 0 && bishopColors.count == 1 { return true }
        return false
    }

    /// Outcome ignoring repetition (which needs game history).
    func outcome() -> GameOutcome? {
        if !hasLegalMove() {
            return inCheck ? .checkmate(winner: side.opposite) : .stalemate
        }
        if insufficientMaterial { return .insufficientMaterial }
        if halfmove >= 100 { return .fiftyMove }
        return nil
    }

    func material(of s: Side) -> (pawns: Int, pieces: Int) {
        var pawns = 0, pieces = 0
        let sign = s.sign
        for c in board where c != 0 && (c > 0) == (sign > 0) {
            let k = abs(c)
            if k == 1 { pawns += 1 } else if k != 6 { pieces += Kind(rawValue: k)!.value }
        }
        return (pawns, pieces)
    }

    func hasOnlyKing(_ s: Side) -> Bool {
        let m = material(of: s)
        return m.pawns == 0 && m.pieces == 0
    }

    // MARK: Notation

    func san(_ m: Move) -> String {
        guard let piece = piece(at: m.from) else { return m.uci }
        var s = ""
        if piece.kind == .king && abs(m.to - m.from) == 2 {
            s = m.to > m.from ? "O-O" : "O-O-O"
        } else if piece.kind == .pawn {
            if isCapture(m) { s += String(Array("abcdefgh")[m.from & 7]) + "x" }
            s += Square.name(m.to)
            if let p = m.promotion { s += "=" + p.letter }
        } else {
            s += piece.kind.letter
            let others = legalMoves().filter {
                $0.to == m.to && $0.from != m.from && self.board[$0.from] == piece.code
            }
            if !others.isEmpty {
                let sameFile = others.contains { $0.from & 7 == m.from & 7 }
                let sameRank = others.contains { $0.from >> 3 == m.from >> 3 }
                let fname = String(Array("abcdefgh")[m.from & 7])
                if !sameFile {
                    s += fname
                } else if !sameRank {
                    s += "\((m.from >> 3) + 1)"
                } else {
                    s += Square.name(m.from)
                }
            }
            if isCapture(m) { s += "x" }
            s += Square.name(m.to)
        }
        let after = making(m)
        if after.inCheck { s += after.hasLegalMove() ? "+" : "#" }
        return s
    }

    /// Basic sanity checks used by the puzzle verifier.
    var isLegalSetup: Bool {
        for sq in 0..<64 where abs(board[sq]) == 1 {
            let r = sq >> 3
            if r == 0 || r == 7 { return false }
        }
        if Square.distance(whiteKing, blackKing) < 2 { return false }
        // Side not to move must not be in check.
        return !isAttacked(kingSquare(side.opposite), by: side)
    }
}
