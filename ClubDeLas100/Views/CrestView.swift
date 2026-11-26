import SwiftUI

/// Escudo simplificado: solo los colores del club, sin escudos oficiales.
struct CrestView: View {
    let team: String
    var size: CGFloat = 30

    var body: some View {
        let c = Teams.info(team).crest
        let a = Color(hex: c.a), b = Color(hex: c.b)
        ZStack {
            pattern(c.pattern, a, b)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 1.5))
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func pattern(_ p: CrestPattern, _ a: Color, _ b: Color) -> some View {
        switch p {
        case .solid:
            a
        case .vStripes:
            HStack(spacing: 0) { a; b; a; b }
        case .hStripes:
            VStack(spacing: 0) { a; b; a; b; a }
        case .band:
            GeometryReader { g in
                VStack(spacing: 0) {
                    a.frame(height: g.size.height * 0.36)
                    b.frame(height: g.size.height * 0.28)
                    a
                }
            }
        case .bottom:
            GeometryReader { g in
                VStack(spacing: 0) {
                    a.frame(height: g.size.height * 0.66)
                    b
                }
            }
        case .half:
            HStack(spacing: 0) { a; b }
        case .sash:
            ZStack {
                a
                b.frame(width: size * 0.34, height: size * 1.6).rotationEffect(.degrees(-45))
            }
        case .ring:
            ZStack {
                a
                Circle().strokeBorder(b, lineWidth: max(2, size * 0.1))
            }
        }
    }
}
