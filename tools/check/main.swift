import Foundation
// each line: fen ; time
let input = (try? String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)) ?? ""
for line in input.split(separator: "\n") where !line.hasPrefix("#") {
  let parts = line.split(separator: ";")
  let fen = String(parts[0]).trimmingCharacters(in: .whitespaces)
  let t = parts.count > 1 ? Double(parts[1].trimmingCharacters(in: .whitespaces))! : 3
  guard let p = Position(fen: fen) else { print("BAD FEN", fen); continue }
  let r = ChessEngine(ttBits: 20).search(p, timeLimit: t)
  // also list scores of each root move briefly
  var per: [(String, Int)] = []
  if CommandLine.arguments.count > 2 {
    for m in p.legalMoves() { per.append((p.san(m), -ChessEngine(ttBits: 20).search(p.making(m), timeLimit: t / 3).score)) }
    per.sort { $0.1 > $1.1 }
  }
  print("\(p.isLegalSetup ? "" : "ILLEGAL ")\(fen) => \(r.move.map { p.san($0) } ?? "-") \(r.score) d\(r.depth)", per.prefix(6).map { "\($0.0):\($0.1)" }.joined(separator: " "))
}
