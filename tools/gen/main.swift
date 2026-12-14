import Foundation

struct RNG { var s: UInt64
  mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
  mutating func int(_ n: Int) -> Int { Int(next() % UInt64(n)) }
}

// args: whitePieces blackPieces n count seed quiet(0/1/2: 0 any, 1 quiet first move, 2 check first)
let a = CommandLine.arguments
let wp = a[1] == "-" ? "" : a[1], bp = a[2] == "-" ? "" : a[2]
let n = Int(a[3])!, want = Int(a[4])!
var rng = RNG(s: UInt64(a[5])!)
let quiet = Int(a[6]) ?? 0
let maxTries = 4_000_000
var found = 0
var seen = Set<String>()
let codes: [Character: Int8] = ["P":1,"N":2,"B":3,"R":4,"Q":5,"p":-1,"n":-2,"b":-3,"r":-4,"q":-5]
for _ in 0..<maxTries {
  if found >= want { break }
  var p = Position()
  // defender (black) king near edge
  var bk: Int
  repeat { bk = rng.int(64) } while !( (bk >> 3) >= 5 || (bk & 7) == 0 || (bk & 7) == 7 )
  if rng.int(3) > 0 && (bk >> 3) < 6 { continue }
  var wk: Int
  repeat { wk = rng.int(64) } while Square.distance(wk, bk) < 2 || Square.distance(wk, bk) > 4
  p.board[bk] = -6; p.board[wk] = 6; p.blackKing = bk; p.whiteKing = wk
  var ok = true
  for ch in wp + bp {
    let c = codes[ch]!
    var sq = 0, t = 0
    repeat {
      sq = rng.int(64); t += 1
      if abs(c) == 1 {
        let r = sq >> 3
        if c == 1 && !(1...5).contains(r) { continue }
        if c == -1 && !(2...6).contains(r) { continue }
        // black pawns tend to sit near their king
        if c == -1 && Square.distance(sq, bk) > 2 { continue }
      }
      if c < 0 && abs(c) > 1 && Square.distance(sq, bk) > 3 { continue }
      if p.board[sq] == 0 { break }
    } while t < 200
    if p.board[sq] != 0 { ok = false; break }
    p.board[sq] = c
  }
  if !ok { continue }
  p.side = .white
  guard p.isLegalSetup, !p.inCheck else { continue }
  // the defender must not be stalemated-looking (needs legal moves if it were to move)
  var q = p; q.side = .black
  guard q.legalMoves().count >= 1 else { continue }
  // white material must not be en prise trivially to a bare king? skip
  let e = ChessEngine()
  var shallow = false
  for k in 1..<n where e.canMate(p, in: k) { shallow = true; break }
  if shallow { continue }
  guard e.canMate(p, in: n) else { continue }
  let sols = e.allMateMoves(p, in: n)
  guard sols.count == 1 else { continue }
  let m = sols[0]
  let child = p.making(m)
  if quiet == 1 && (child.inCheck || p.isCapture(m)) { continue }
  if quiet == 2 && !child.inCheck { continue }
  if p.isCapture(m) && n > 1 { continue }
  let key = p.fen
  if seen.contains(key) { continue }
  seen.insert(key)
  found += 1
  print("\(key) | \(p.san(m)) | replies=\(child.legalMoves().count)")
  fflush(stdout)
}
