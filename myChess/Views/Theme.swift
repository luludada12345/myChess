import SwiftUI

enum Theme {
    // Board
    static let lightSquare = Color(red: 0.937, green: 0.871, blue: 0.757)
    static let darkSquare = Color(red: 0.690, green: 0.522, blue: 0.392)
    static let boardFrame = Color(red: 0.333, green: 0.231, blue: 0.165)
    static let lastMove = Color(red: 0.98, green: 0.82, blue: 0.29).opacity(0.55)
    static let selected = Color(red: 0.36, green: 0.68, blue: 0.53).opacity(0.65)
    static let hint = Color(red: 0.27, green: 0.55, blue: 0.95)
    static let check = Color(red: 0.92, green: 0.22, blue: 0.20)

    // App
    static let ink = Color(red: 0.16, green: 0.13, blue: 0.11)
    static let gold = Color(red: 0.95, green: 0.70, blue: 0.20)
    static let success = Color(red: 0.22, green: 0.66, blue: 0.45)
    static let failure = Color(red: 0.88, green: 0.33, blue: 0.29)

    static var background: some View {
        LinearGradient(colors: [Color(red: 0.98, green: 0.96, blue: 0.92),
                                Color(red: 0.94, green: 0.90, blue: 0.83)],
                       startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

struct CardBackground: ViewModifier {
    var corner: CGFloat = 20
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(.white.opacity(0.78))
                    .shadow(color: .black.opacity(0.07), radius: 12, y: 5)
            )
    }
}

extension View {
    func card(corner: CGFloat = 20) -> some View { modifier(CardBackground(corner: corner)) }
}

/// A chess piece drawn from typographic glyphs: a solid body with a crisp outline.
struct PieceView: View {
    let piece: Piece
    let size: CGFloat

    private var solidGlyph: String {
        switch piece.kind {
        case .king: return "\u{265A}"
        case .queen: return "\u{265B}"
        case .rook: return "\u{265C}"
        case .bishop: return "\u{265D}"
        case .knight: return "\u{265E}"
        case .pawn: return "\u{265F}\u{FE0E}"
        }
    }

    private var outlineGlyph: String {
        switch piece.kind {
        case .king: return "\u{2654}"
        case .queen: return "\u{2655}"
        case .rook: return "\u{2656}"
        case .bishop: return "\u{2657}"
        case .knight: return "\u{2658}"
        case .pawn: return "\u{2659}\u{FE0E}"
        }
    }

    var body: some View {
        let font = Font.system(size: size * 1.18)
        ZStack {
            if piece.side == .white {
                Text(solidGlyph).font(font).foregroundStyle(Color.white)
                Text(outlineGlyph).font(font).foregroundStyle(Color(red: 0.13, green: 0.11, blue: 0.10))
            } else {
                Text(solidGlyph).font(font).foregroundStyle(Color(red: 0.13, green: 0.11, blue: 0.10))
            }
        }
        .shadow(color: .black.opacity(0.3), radius: size * 0.03, x: 0, y: size * 0.035)
        .offset(y: -size * 0.04)
        .frame(width: size, height: size)
    }
}
