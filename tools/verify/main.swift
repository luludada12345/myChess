import Foundation
let lines = try! String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8).split(separator: "\n")
var failures = 0
for line in lines {
  let f = line.split(separator: "\t").map(String.init)
  let id = f[0], goal = f[1], fen = f[2]
  guard let p = Position(fen: fen) else { print("#\(id) BAD FEN"); failures += 1; continue }
  var msg = ""
  var ok = p.isLegalSetup && p.outcome() == nil
  if !ok { msg = "illegal/finished" }
  if ok && goal.hasPrefix("mate") {
    let n = Int(goal.dropFirst(4))!
    let e = ChessEngine(ttBits: 10)
    let shorter = (1..<n).contains { e.canMate(p, in: $0) }
    let sols = e.allMateMoves(p, in: n)
    ok = !shorter && !sols.isEmpty
    msg = "mate\(n) shorter=\(shorter) keys=\(sols.map { p.san($0) })"
  } else if ok {
    let r = ChessEngine(ttBits: 20).search(p, timeLimit: 2)
    let s = r.score
    if goal.hasPrefix("draw") { ok = s >= -450 } else { ok = s >= 400 }
    msg = "\(goal) best=\(r.move.map { p.san($0) } ?? "-") score=\(s) d\(r.depth)"
  }
  if !ok { failures += 1 }
  print("\(ok ? "OK  " : "FAIL") #\(id) \(msg)")
}
print("failures: \(failures)")
