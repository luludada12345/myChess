import SwiftUI

struct HomeView: View {
    @Environment(ProgressStore.self) private var progress
    @State private var path: [Puzzle] = []
    @State private var confirmReset = false

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Theme.background
                ScrollView {
                    VStack(spacing: 22) {
                        hero
                        ForEach(PuzzleLibrary.chapters) { chapter in
                            ChapterCard(chapter: chapter) { path.append($0) }
                        }
                        footer
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 30)
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("残局百练")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("重置所有进度", systemImage: "trash", role: .destructive) { confirmReset = true }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .confirmationDialog("确定要清除全部关卡进度吗？", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("清除进度", role: .destructive) { progress.reset() }
            }
            .navigationDestination(for: Puzzle.self) { puzzle in
                PuzzleView(puzzle: puzzle) { next in
                    if !path.isEmpty { path[path.count - 1] = next }
                }
                .id(puzzle.id)
            }
        }
        .tint(Theme.ink)
        .onAppear {
            // Debug aid: launch with `-openPuzzle N` to jump straight into a puzzle.
            let id = UserDefaults.standard.integer(forKey: "openPuzzle")
            if id > 0, path.isEmpty, let p = PuzzleLibrary.all.first(where: { $0.id == id }) { path = [p] }
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 18) {
                ProgressRing(fraction: Double(progress.solvedCount) / Double(PuzzleLibrary.all.count))
                    .frame(width: 92, height: 92)
                    .overlay {
                        VStack(spacing: 0) {
                            Text("\(progress.solvedCount)")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                            Text("/ \(PuzzleLibrary.all.count)")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                        .foregroundStyle(Theme.ink)
                    }
                VStack(alignment: .leading, spacing: 6) {
                    Text("国际象棋残局训练")
                        .font(.system(.title3, design: .serif).weight(.bold))
                        .foregroundStyle(Theme.ink)
                    Text("从一步杀到大师名局，循序渐进的 100 道练习。")
                        .font(.footnote)
                        .foregroundStyle(Theme.ink.opacity(0.65))
                    HStack(spacing: 4) {
                        Image(systemName: "star.fill").foregroundStyle(Theme.gold)
                        Text("\(progress.totalStars) / \(PuzzleLibrary.all.count * 3)")
                            .font(.footnote.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Theme.ink.opacity(0.8))
                    }
                }
                Spacer(minLength: 0)
            }
            if let next = progress.nextUnsolved {
                Button {
                    path.append(next)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(progress.solvedCount == 0 ? "开始练习" : "继续练习")
                                .font(.headline)
                            Text("第 \(next.id) 关 · \(next.title)")
                                .font(.caption)
                                .opacity(0.85)
                        }
                        Spacer()
                        Image(systemName: "play.fill")
                            .font(.title3)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(LinearGradient(colors: [Color(red: 0.36, green: 0.25, blue: 0.18), Color(red: 0.55, green: 0.38, blue: 0.25)],
                                                 startPoint: .leading, endPoint: .trailing))
                    )
                }
                .buttonStyle(.plain)
            } else {
                Label("全部通关，太厉害了！", systemImage: "crown.fill")
                    .font(.headline)
                    .foregroundStyle(Theme.gold)
            }
        }
        .padding(18)
        .card(corner: 24)
        .padding(.top, 6)
    }

    private var footer: some View {
        Text("提示：独立完成得 3 星，悔棋或重来得 2 星，使用提示得 1 星。")
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(.top, 4)
    }
}

struct ProgressRing: View {
    let fraction: Double

    var body: some View {
        ZStack {
            Circle().stroke(Color.black.opacity(0.07), lineWidth: 10)
            Circle()
                .trim(from: 0, to: max(0.001, fraction))
                .stroke(AngularGradient(colors: [Theme.gold, .orange, Theme.gold], center: .center),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.6), value: fraction)
        }
    }
}

struct ChapterCard: View {
    @Environment(ProgressStore.self) private var progress
    let chapter: Chapter
    let open: (Puzzle) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 5)

    var body: some View {
        let puzzles = chapter.puzzles
        let solved = progress.solved(in: chapter)
        let nextID = progress.nextUnsolved?.id
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: chapter.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 44, height: 44)
                    .overlay(Image(systemName: chapter.symbol).font(.system(size: 20, weight: .semibold)).foregroundStyle(.white))
                VStack(alignment: .leading, spacing: 2) {
                    Text("第\(chineseNumber(chapter.id))章 · \(chapter.name)")
                        .font(.system(.headline, design: .serif))
                        .foregroundStyle(Theme.ink)
                    Text(chapter.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(solved)/\(puzzles.count)")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(solved == puzzles.count ? Theme.success : Theme.ink.opacity(0.6))
            }
            ProgressView(value: Double(solved), total: Double(max(puzzles.count, 1)))
                .tint(chapter.colors.last)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(puzzles) { puzzle in
                    LevelTile(puzzle: puzzle,
                              stars: progress.stars[puzzle.id] ?? 0,
                              isNext: puzzle.id == nextID,
                              colors: chapter.colors)
                        .onTapGesture { open(puzzle) }
                }
            }
        }
        .padding(16)
        .card(corner: 22)
    }

    private func chineseNumber(_ n: Int) -> String {
        ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九", "十"][min(n, 10)]
    }
}

struct LevelTile: View {
    let puzzle: Puzzle
    let stars: Int
    let isNext: Bool
    let colors: [Color]

    @State private var pulse = false

    var body: some View {
        let solved = stars > 0
        VStack(spacing: 3) {
            Text("\(puzzle.id)")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(solved ? .white : Theme.ink)
            HStack(spacing: 1) {
                ForEach(0..<3, id: \.self) { i in
                    Image(systemName: "star.fill")
                        .font(.system(size: 7))
                        .foregroundStyle(solved ? (i < stars ? Color.white : Color.white.opacity(0.35)) : Color.black.opacity(0.12))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 58)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(solved ? AnyShapeStyle(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                             : AnyShapeStyle(Color(red: 0.97, green: 0.95, blue: 0.91)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isNext ? (colors.last ?? .orange) : Color.black.opacity(solved ? 0 : 0.06), lineWidth: isNext ? 2.5 : 1)
                .scaleEffect(isNext && pulse ? 1.06 : 1)
                .opacity(isNext && pulse ? 0.6 : 1)
        )
        .contentShape(Rectangle())
        .onAppear {
            if isNext {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
            }
        }
    }
}
