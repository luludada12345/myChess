import Foundation
func perft(_ p: Position, _ d: Int) -> Int {
    if d == 0 { return 1 }
    let ms = p.legalMoves()
    if d == 1 { return ms.count }
    return ms.reduce(0) { $0 + perft(p.making($1), d - 1) }
}
let tests: [(String, Int, Int)] = [
 ("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", 4, 197281),
 ("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", 3, 97862),
 ("8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", 5, 674624),
 ("r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", 4, 422333),
 ("rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", 3, 62379),
]
for (fen, d, exp) in tests {
    let t = Date()
    let n = perft(Position(fen: fen)!, d)
    print(n == exp ? "OK " : "FAIL", n, exp, String(format: "%.2fs", Date().timeIntervalSince(t)))
}
let e = ChessEngine()
let r = e.search(Position(fen: "8/8/8/8/8/2k5/8/K1Q5 w - - 0 1")!, timeLimit: 1)
print(r.move!.uci, r.score, r.depth)
