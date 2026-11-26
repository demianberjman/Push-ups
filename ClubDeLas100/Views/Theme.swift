import SwiftUI

extension Color {
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

enum Theme {
    static let navy = Color(hex: "#061533")
    static let card = Color(hex: "#0E2250")
    static let card2 = Color(hex: "#152B60")
    static let text = Color(hex: "#F2F5FC")
    static let mute = Color(hex: "#8C9CC2")
    static let rule = Color(hex: "#1C3268")
    static let gold = Color(hex: "#F5B800")
    static let goldInk = Color(hex: "#1A1300")
    static let win = Color(hex: "#2FBF71")
    static let draw = Color(hex: "#7D8BAE")
    static let loss = Color(hex: "#F0505A")
    static let night = Color(hex: "#0B0904")
    static let copaCard = Color.white.opacity(0.06)
    static let unmet = Color(hex: "#3B5390")

    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy).width(.condensed) }
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font { .system(size: size, weight: weight, design: .monospaced) }

    static func background(copa: Bool) -> some View {
        Group {
            if copa {
                RadialGradient(colors: [Color(hex: "#3A2A05"), night, Color(hex: "#06070C")],
                               center: .top, startRadius: 0, endRadius: 700)
            } else {
                navy
            }
        }
        .ignoresSafeArea()
    }
}

/// Tarjeta base de la app. En noches de Copa pasa a negro y dorado.
struct CardStyle: ViewModifier {
    var copa = false
    func body(content: Content) -> some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(copa ? Theme.copaCard : Theme.card)
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(copa ? Theme.gold.opacity(0.18) : .clear))
            .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

extension View {
    func card(copa: Bool = false) -> some View { modifier(CardStyle(copa: copa)) }
}

struct Chip: View {
    let text: String
    var copa = false
    var body: some View {
        Text(text.uppercased())
            .font(Theme.mono(10.5))
            .tracking(0.5)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(copa ? Color(hex: "#3A2A05") : Theme.card2)
            .foregroundStyle(copa ? Theme.gold : Color(hex: "#AFC4F5"))
            .clipShape(Capsule())
    }
}

struct Badge: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text)
            .font(Theme.mono(10))
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(color)
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 5))
    }
}

struct ProgressLine: View {
    let value: Double
    var color: Color = Theme.gold
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.rule)
                Capsule().fill(color).frame(width: max(0, min(1, value)) * g.size.width)
            }
        }
        .frame(height: 7)
        .animation(.easeOut(duration: 0.4), value: value)
    }
}

struct PrimaryButton: View {
    let title: String
    var enabled = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title.uppercased())
                .font(Theme.display(20))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Theme.gold)
                .foregroundStyle(Theme.goldInk)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .opacity(enabled ? 1 : 0.4)
        }
        .disabled(!enabled)
    }
}

struct SecondaryButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Theme.card2)
                .foregroundStyle(Theme.text)
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }
    }
}
