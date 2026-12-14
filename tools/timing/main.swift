import Foundation
for fen in ["5k2/8/3R4/6K1/8/8/8/8 w - - 0 1","Q7/8/7k/3K4/8/8/8/8 w - - 0 1","8/k7/3K2N1/8/8/3B4/8/8 w - - 0 1","kn6/7Q/3K4/8/8/8/8/8 w - - 0 1","7k/5r2/7K/5r2/8/5R2/8/1R6 w - - 0 1"] {
  let p = Position(fen: fen)!
  let t = Date()
  let key = ChessEngine(ttBits: 10).mateMove(p, in: fen.contains("5r2") ? 3 : 4)!
  let t1 = Date().timeIntervalSince(t)
  let pos = p.making(key)
  let t2 = Date()
  let e = ChessEngine(ttBits: 10)
  let ok = e.defenderLoses(pos, in: 3)
  var best = -1
  for r in pos.legalMoves() { best = max(best, e.mateDistance(pos.making(r), limit: 3) ?? 9) }
  print(fen, "hint", String(format: "%.2fs", t1), "verify+reply", ok, best, String(format: "%.2fs", Date().timeIntervalSince(t2)))
}
