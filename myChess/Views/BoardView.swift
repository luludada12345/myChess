import SwiftUI

struct BoardView: View {
    @Bindable var session: PuzzleSession
    var flipped: Bool

    @State private var dragFrom: Int?
    @State private var dragLocation: CGPoint = .zero

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cell = side / 8
            ZStack(alignment: .topLeading) {
                squares(cell: cell)
                highlights(cell: cell)
                pieceLayer(cell: cell)
                if let hint = session.hint {
                    HintArrow(from: center(of: hint.from, cell: cell), to: center(of: hint.to, cell: cell), cell: cell)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
                targetDots(cell: cell)
                if let pending = session.pendingPromotion {
                    PromotionPicker(side: session.userSide, cell: cell) { kind in
                        session.choosePromotion(kind)
                    }
                    .position(promotionAnchor(for: pending.to, cell: cell, boardSide: side))
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
                }
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
            .gesture(boardGesture(cell: cell))
            .padding(0)
        }
        .aspectRatio(1, contentMode: .fit)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(LinearGradient(colors: [Theme.boardFrame, Theme.boardFrame.opacity(0.85)],
                                     startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.25), radius: 18, y: 10)
        )
        .animation(.easeInOut(duration: 0.15), value: session.selected)
        .animation(.easeInOut(duration: 0.2), value: session.hint)
    }

    // MARK: Geometry

    private func square(row: Int, col: Int) -> Int {
        flipped ? row * 8 + (7 - col) : (7 - row) * 8 + col
    }

    private func origin(of sq: Int, cell: CGFloat) -> CGPoint {
        let file = sq & 7, rank = sq >> 3
        let col = flipped ? 7 - file : file
        let row = flipped ? rank : 7 - rank
        return CGPoint(x: CGFloat(col) * cell, y: CGFloat(row) * cell)
    }

    private func center(of sq: Int, cell: CGFloat) -> CGPoint {
        let o = origin(of: sq, cell: cell)
        return CGPoint(x: o.x + cell / 2, y: o.y + cell / 2)
    }

    private func squareAt(_ p: CGPoint, cell: CGFloat) -> Int? {
        let col = Int(floor(p.x / cell)), row = Int(floor(p.y / cell))
        guard (0..<8).contains(col), (0..<8).contains(row) else { return nil }
        return square(row: row, col: col)
    }

    private func promotionAnchor(for sq: Int, cell: CGFloat, boardSide: CGFloat) -> CGPoint {
        let c = center(of: sq, cell: cell)
        let x = min(max(c.x, cell * 2.2), boardSide - cell * 2.2)
        let y = c.y < boardSide / 2 ? c.y + cell * 0.9 : c.y - cell * 0.9
        return CGPoint(x: x, y: y)
    }

    // MARK: Layers

    private func squares(cell: CGFloat) -> some View {
        VStack(spacing: 0) {
            ForEach(0..<8, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<8, id: \.self) { col in
                        let sq = square(row: row, col: col)
                        let light = Square.isLight(sq)
                        ZStack(alignment: .topLeading) {
                            Rectangle().fill(light ? Theme.lightSquare : Theme.darkSquare)
                            if col == 0 {
                                Text("\((sq >> 3) + 1)")
                                    .font(.system(size: cell * 0.2, weight: .bold, design: .rounded))
                                    .foregroundStyle(light ? Theme.darkSquare : Theme.lightSquare)
                                    .padding(.leading, cell * 0.06)
                                    .padding(.top, cell * 0.04)
                            }
                            if row == 7 {
                                Text(String(Array("abcdefgh")[sq & 7]))
                                    .font(.system(size: cell * 0.2, weight: .bold, design: .rounded))
                                    .foregroundStyle(light ? Theme.darkSquare : Theme.lightSquare)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                                    .padding(.trailing, cell * 0.06)
                                    .padding(.bottom, cell * 0.03)
                            }
                        }
                        .frame(width: cell, height: cell)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func highlights(cell: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            if let m = session.lastMove {
                ForEach([m.from, m.to], id: \.self) { sq in
                    Rectangle().fill(Theme.lastMove)
                        .frame(width: cell, height: cell)
                        .offset(x: origin(of: sq, cell: cell).x, y: origin(of: sq, cell: cell).y)
                }
            }
            if let s = session.selected {
                Rectangle().fill(Theme.selected)
                    .frame(width: cell, height: cell)
                    .offset(x: origin(of: s, cell: cell).x, y: origin(of: s, cell: cell).y)
            }
            if let k = session.checkSquare {
                Circle()
                    .fill(RadialGradient(colors: [Theme.check.opacity(0.95), Theme.check.opacity(0.0)],
                                         center: .center, startRadius: 0, endRadius: cell * 0.62))
                    .frame(width: cell, height: cell)
                    .offset(x: origin(of: k, cell: cell).x, y: origin(of: k, cell: cell).y)
            }
        }
        .allowsHitTesting(false)
    }

    private func pieceLayer(cell: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(session.pieces) { item in
                let dragging = dragFrom == item.square && item.piece.side == session.userSide
                let pos = dragging ? dragLocation : center(of: item.square, cell: cell)
                PieceView(piece: item.piece, size: cell)
                    .scaleEffect(dragging ? 1.25 : 1)
                    .position(pos)
                    .zIndex(dragging ? 10 : 1)
            }
        }
        .frame(width: cell * 8, height: cell * 8, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private func targetDots(cell: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(session.legalTargets, id: \.self) { sq in
                let occupied = session.position.board[sq] != 0
                Group {
                    if occupied {
                        Circle()
                            .strokeBorder(Color.black.opacity(0.22), lineWidth: cell * 0.08)
                            .padding(cell * 0.04)
                    } else {
                        Circle()
                            .fill(Color.black.opacity(0.2))
                            .frame(width: cell * 0.3, height: cell * 0.3)
                    }
                }
                .frame(width: cell, height: cell)
                .offset(x: origin(of: sq, cell: cell).x, y: origin(of: sq, cell: cell).y)
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: Gesture

    private func boardGesture(cell: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                guard session.pendingPromotion == nil else { return }
                let moved = hypot(value.translation.width, value.translation.height)
                if dragFrom == nil, moved > 6,
                   let sq = squareAt(value.startLocation, cell: cell),
                   let p = session.position.piece(at: sq), p.side == session.userSide,
                   session.state == .playing, session.position.side == session.userSide {
                    dragFrom = sq
                    session.selected = sq
                }
                if dragFrom != nil { dragLocation = value.location }
            }
            .onEnded { value in
                guard session.pendingPromotion == nil else { return }
                if let from = dragFrom {
                    dragFrom = nil
                    if let to = squareAt(value.location, cell: cell), to != from {
                        if !session.drop(from: from, to: to) { session.selected = nil }
                    }
                } else if let sq = squareAt(value.location, cell: cell) {
                    session.tap(square: sq)
                }
            }
    }
}

struct HintArrow: View {
    let from: CGPoint
    let to: CGPoint
    let cell: CGFloat

    var body: some View {
        Canvas { ctx, _ in
            let dx = to.x - from.x, dy = to.y - from.y
            let len = max(hypot(dx, dy), 1)
            let ux = dx / len, uy = dy / len
            let head = cell * 0.38
            let width = cell * 0.16
            let end = CGPoint(x: to.x - ux * head * 0.9, y: to.y - uy * head * 0.9)
            var shaft = Path()
            shaft.move(to: CGPoint(x: from.x + ux * cell * 0.2, y: from.y + uy * cell * 0.2))
            shaft.addLine(to: end)
            ctx.stroke(shaft, with: .color(Theme.hint.opacity(0.8)), style: StrokeStyle(lineWidth: width, lineCap: .round))
            var tip = Path()
            tip.move(to: to)
            tip.addLine(to: CGPoint(x: end.x - uy * head * 0.6, y: end.y + ux * head * 0.6))
            tip.addLine(to: CGPoint(x: end.x + uy * head * 0.6, y: end.y - ux * head * 0.6))
            tip.closeSubpath()
            ctx.fill(tip, with: .color(Theme.hint.opacity(0.85)))
        }
    }
}

struct PromotionPicker: View {
    let side: Side
    let cell: CGFloat
    let onPick: (Kind?) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach([Kind.queen, .rook, .bishop, .knight], id: \.self) { kind in
                Button {
                    onPick(kind)
                } label: {
                    PieceView(piece: Piece(kind: kind, side: side), size: cell * 0.95)
                        .background(Circle().fill(Theme.lightSquare))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .background(
            Capsule().fill(.white)
                .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
        )
    }
}
