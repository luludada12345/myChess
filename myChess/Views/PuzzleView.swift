import SwiftUI

struct PuzzleView: View {
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @State private var session: PuzzleSession
    @State private var showResult = false
    let onNext: (Puzzle) -> Void

    init(puzzle: Puzzle, onNext: @escaping (Puzzle) -> Void) {
        _session = State(initialValue: PuzzleSession(puzzle: puzzle))
        self.onNext = onNext
    }

    private var puzzle: Puzzle { session.puzzle }
    private var chapter: Chapter { PuzzleLibrary.chapters[puzzle.chapter - 1] }
    private var nextPuzzle: Puzzle? { PuzzleLibrary.all.first { $0.id == puzzle.id + 1 } }

    var body: some View {
        ZStack {
            Theme.background
            ScrollView {
                VStack(spacing: 12) {
                    header
                    BoardView(session: session, flipped: session.userSide == .black)
                        .frame(maxWidth: 560)
                    VStack(spacing: 0) {
                        statusBar
                        Divider().padding(.horizontal, 14)
                        moveList
                    }
                    .card(corner: 18)
                    controls
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)

            if showResult {
                resultOverlay
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .navigationTitle("第 \(puzzle.id) 关")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .sensoryFeedback(.success, trigger: session.isSolved) { _, new in new }
        .sensoryFeedback(.impact(weight: .light), trigger: session.moves.count)
        .onChange(of: session.state) { _, new in
            switch new {
            case .success:
                progress.record(puzzle.id, stars: session.earnedStars)
                Task {
                    try? await Task.sleep(for: .milliseconds(650))
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { showResult = true }
                }
            case .failed:
                break
            default:
                showResult = false
            }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Label(chapter.name, systemImage: chapter.symbol)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(LinearGradient(colors: chapter.colors, startPoint: .leading, endPoint: .trailing)))
                    .foregroundStyle(.white)
                Spacer()
                StarsView(count: progress.stars[puzzle.id] ?? 0, size: 13)
            }
            Text(puzzle.title)
                .font(.system(.title3, design: .serif).weight(.bold))
                .foregroundStyle(Theme.ink)
            HStack(spacing: 8) {
                SideBadge(side: session.userSide)
                Text(puzzle.goal.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text("·").foregroundStyle(.secondary)
                Text(session.progressText)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Text(puzzle.tip)
                .font(.footnote)
                .foregroundStyle(Theme.ink.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .card()
        .padding(.top, 4)
    }

    // MARK: Status

    private var statusColor: Color {
        switch session.state {
        case .success: return Theme.success
        case .failed: return Theme.failure
        case .thinking: return .orange
        case .playing: return session.position.inCheck ? Theme.failure : Theme.ink.opacity(0.75)
        }
    }

    private var statusIcon: String {
        switch session.state {
        case .success: return "checkmark.seal.fill"
        case .failed: return "xmark.octagon.fill"
        case .thinking: return "hourglass"
        case .playing: return session.hint != nil ? "lightbulb.fill" : "hand.point.up.left.fill"
        }
    }

    private var statusBar: some View {
        HStack(spacing: 10) {
            if session.state == .thinking {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: statusIcon)
                    .symbolEffect(.bounce, value: session.state)
            }
            Text(session.message)
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
            Spacer(minLength: 0)
            if case .failed = session.state {
                Button {
                    withAnimation { session.undo() }
                } label: {
                    Text("再试一次").font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.failure)
                .controlSize(.small)
            }
        }
        .foregroundStyle(statusColor)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 50)
        .animation(.easeInOut(duration: 0.2), value: session.state)
    }

    // MARK: Moves

    private var moveList: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if session.moves.isEmpty {
                        Text("走法记录将显示在这里")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(Array(session.moves.enumerated()), id: \.element.id) { index, record in
                        HStack(spacing: 3) {
                            if record.side == .white || index == 0 {
                                Text(record.side == .white ? "\(record.number)." : "\(record.number)…")
                                    .foregroundStyle(.secondary)
                            }
                            Text(Notation.figurine(record.san, side: record.side))
                                .fontWeight(record.side == session.userSide ? .semibold : .regular)
                        }
                        .font(.system(.subheadline, design: .rounded))
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .background(
                            Capsule().fill(record.side == session.userSide ? Theme.gold.opacity(0.18) : Color.black.opacity(0.05))
                        )
                        .id(record.id)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            .onChange(of: session.moves.count) {
                if let last = session.moves.last {
                    withAnimation { proxy.scrollTo(last.id, anchor: .trailing) }
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44)
    }

    // MARK: Controls

    private var controls: some View {
        HStack(spacing: 12) {
            ControlButton(title: "悔棋", symbol: "arrow.uturn.backward", enabled: session.canUndo) {
                session.undo()
            }
            ControlButton(title: "重来", symbol: "arrow.counterclockwise", enabled: session.state != .thinking) {
                showResult = false
                session.restart()
            }
            ControlButton(title: "提示", symbol: "lightbulb", enabled: session.state == .playing) {
                session.requestHint()
            }
            ControlButton(title: "下一关", symbol: "chevron.right", enabled: nextPuzzle != nil && (session.isSolved || progress.isSolved(puzzle.id)), prominent: session.isSolved) {
                if let n = nextPuzzle { onNext(n) }
            }
        }
    }

    // MARK: Result

    private var resultOverlay: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
                .onTapGesture { withAnimation { showResult = false } }
            VStack(spacing: 16) {
                ZStack {
                    Circle().fill(LinearGradient(colors: [Theme.gold, .orange], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 86, height: 86)
                        .shadow(color: .orange.opacity(0.4), radius: 14, y: 6)
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(.white)
                        .symbolEffect(.bounce, value: showResult)
                }
                Text("挑战成功")
                    .font(.system(.title, design: .serif).weight(.bold))
                    .foregroundStyle(Theme.ink)
                StarsView(count: session.earnedStars, size: 28)
                Text(starExplanation)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text(session.message)
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink.opacity(0.8))
                    .multilineTextAlignment(.center)
                VStack(spacing: 10) {
                    if let n = nextPuzzle {
                        Button {
                            onNext(n)
                        } label: {
                            Label("下一关 · 第 \(n.id) 关", systemImage: "arrow.right")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.success)
                    } else {
                        Text("🎉 你已完成全部 100 道残局！")
                            .font(.headline)
                    }
                    HStack(spacing: 10) {
                        Button {
                            withAnimation { showResult = false }
                            session.restart()
                        } label: {
                            Text("再练一次").frame(maxWidth: .infinity).padding(.vertical, 4)
                        }
                        .buttonStyle(.bordered)
                        Button {
                            withAnimation { showResult = false }
                        } label: {
                            Text("查看棋盘").frame(maxWidth: .infinity).padding(.vertical, 4)
                        }
                        .buttonStyle(.bordered)
                    }
                    .tint(Theme.ink)
                }
                .padding(.top, 4)
            }
            .padding(24)
            .frame(maxWidth: 340)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(.white)
                    .shadow(color: .black.opacity(0.25), radius: 30, y: 12)
            )
            .padding(24)
        }
    }

    private var starExplanation: String {
        switch session.earnedStars {
        case 3: return "完美！独立完成，没有悔棋和提示"
        case 2: return "使用了悔棋或重来"
        default: return "使用了提示"
        }
    }
}

// MARK: - Components

struct ControlButton: View {
    let title: String
    let symbol: String
    var enabled: Bool = true
    var prominent: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                Text(title)
                    .font(.caption.weight(.medium))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .foregroundStyle(prominent ? .white : Theme.ink)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(prominent ? AnyShapeStyle(Theme.success) : AnyShapeStyle(.white.opacity(0.85)))
                    .shadow(color: .black.opacity(0.06), radius: 8, y: 3)
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }
}

struct StarsView: View {
    let count: Int
    var size: CGFloat = 14

    var body: some View {
        HStack(spacing: size * 0.2) {
            ForEach(0..<3, id: \.self) { i in
                Image(systemName: i < count ? "star.fill" : "star")
                    .font(.system(size: size, weight: .semibold))
                    .foregroundStyle(i < count ? Theme.gold : Color.black.opacity(0.18))
            }
        }
    }
}

struct SideBadge: View {
    let side: Side

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(side == .white ? Color.white : Theme.ink)
                .overlay(Circle().stroke(Theme.ink.opacity(0.5), lineWidth: 1))
                .frame(width: 12, height: 12)
            Text(side == .white ? "白先" : "黑先")
                .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 9).padding(.vertical, 4)
        .background(Capsule().fill(Color.black.opacity(0.06)))
        .foregroundStyle(Theme.ink)
    }
}

enum Notation {
    static func figurine(_ san: String, side: Side) -> String {
        let map: [Character: String] = ["K": "♚", "Q": "♛", "R": "♜", "B": "♝", "N": "♞"]
        var out = ""
        for (i, ch) in san.enumerated() {
            // Promotion letters follow "=", piece letters lead the move.
            if let f = map[ch], i == 0 || san[san.index(san.startIndex, offsetBy: i - 1)] == "=" {
                out += f
            } else {
                out.append(ch)
            }
        }
        return out
    }
}
