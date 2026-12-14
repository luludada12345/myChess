import Foundation
struct RNG { var s: UInt64
  mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
  mutating func int(_ n: Int) -> Int { Int(next() % UInt64(n)) }
}
// args: mode(win|draw) white black count seed childTime
let a = CommandLine.arguments
let mode = a[1]
let wp = a[2] == "-" ? "" : a[2], bp = a[3] == "-" ? "" : a[3]
let want = Int(a[4])!
var rng = RNG(s: UInt64(a[5])!)
let childTime = Double(a[6]) ?? 0.4
let codes: [Character: Int8] = ["P":1,"N":2,"B":3,"R":4,"Q":5,"p":-1,"n":-2,"b":-3,"r":-4,"q":-5]
var found = 0
let mover: Side = mode == "win" ? .white : .black
func score(_ p: Position, _ t: Double) -> Int { ChessEngine().search(p, timeLimit: t).score }
while found < want {
  var p = Position()
  var ok = true
  var pawnSquares: [Int] = []
  for ch in wp + bp {
    let c = codes[ch]!
    var sq = 0, t = 0
    repeat {
      sq = rng.int(64); t += 1
      let r = sq >> 3
      if c == 1 && !(1...5).contains(r) { continue }
      if c == -1 && !(2...6).contains(r) { continue }
      if p.board[sq] == 0 { break }
    } while t < 100
    if p.board[sq] != 0 { ok = false; break }
    p.board[sq] = c
    if abs(c) == 1 { pawnSquares.append(sq) }
  }
  if !ok { continue }
  var wk = 0, bk = 0
  repeat { wk = rng.int(64) } while p.board[wk] != 0
  repeat { bk = rng.int(64) } while p.board[bk] != 0 || Square.distance(wk, bk) < 2
  if let ps = pawnSquares.first, Square.distance(wk, ps) > 3 || Square.distance(bk, ps) > 4 { continue }
  p.board[wk] = 6; p.board[bk] = -6; p.whiteKing = wk; p.blackKing = bk
  p.side = mover
  guard p.isLegalSetup, !p.inCheck else { continue }
  let moves = p.legalMoves()
  guard moves.count >= 3 else { continue }
  // quick filter
  let root = score(p, 0.6)
  if mode == "win" { guard root >= 800 else { continue } } else { guard abs(root) <= 450 else { continue } }
  var good: [Move] = []
  var bad = 0, unclear = 0
  for m in moves {
    let s = -score(p.making(m), childTime)
    if mode == "win" {
      if s >= 800 { good.append(m) } else if s <= 450 { bad += 1 } else { unclear += 1 }
    } else {
      if s >= -450 { good.append(m) } else if s <= -800 { bad += 1 } else { unclear += 1 }
    }
    if good.count > 1 || unclear > 0 { break }
  }
  guard good.count == 1, unclear == 0 else { continue }
  // confirm with longer search
  let confirm = -score(p.making(good[0]), childTime * 4)
  if mode == "win" { guard confirm >= 800 else { continue } } else { guard confirm >= -450 else { continue } }
  found += 1
  print("\(p.fen) | \(p.san(good[0])) | bad=\(bad) | root=\(root)")
  fflush(stdout)
}
