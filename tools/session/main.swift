import Foundation
let s = PuzzleSession(puzzle: PuzzleLibrary.all[19]) // #20 mate in 2, key Re5
// play Ra8+ (wrong: a5->a8)
s.tap(square: 32); s.tap(square: 56)
while s.state == .thinking || s.state == .playing && s.moves.count == 1 { try? await Task.sleep(for: .milliseconds(20)) }
print("after wrong move:", s.state, s.moves.map(\.san))
s.undo()
print("after undo:", s.state, s.moves.count, "stars now", s.earnedStars)
