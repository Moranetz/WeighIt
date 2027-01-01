import SwiftUI

// MARK: - Theme: a wall of lit studio signs
//
// Each explanation is a red sign in a yellow frame, like the one on the project page. Every fact
// has a bulb on every sign, and a fact against an explanation puts its bulb out. Facts are on cream
// cue cards. Yellow is for the next thing to press.

enum Theme {
    static let wallTop = Color(hex: "00708C")
    static let wallBottom = Color(hex: "008CA6")
    static let cream = Color(hex: "FFF8E6")
    static let card = Color(hex: "FFF3D4")
    static let field = Color(hex: "FFFCF2")
    static let ink = Color(hex: "0B303B")
    static let inkSoft = Color(hex: "3A5963")
    static let line = Color(hex: "0B303B").opacity(0.22)
    static let yellow = Color(hex: "FFD34D")
    static let orange = Color(hex: "F58A1F")
    static let red = Color(hex: "E3150F")
    static let redHot = Color(hex: "FF5A38")
    static let redOff = Color(hex: "7B2A26")
    static let redInk = Color(hex: "A3120C")
    static let rim = Color(hex: "7A1F08")
}

extension Font {
    /// The slab letters on the signs. Grows with the phone's text size.
    static func sign(_ size: CGFloat, _ style: Font.TextStyle = .title3) -> Font {
        .custom("Rockwell-Bold", size: size, relativeTo: style)
    }
}

struct Wall: View {
    var body: some View {
        LinearGradient(colors: [Theme.wallTop, Theme.wallBottom], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

// MARK: - Bulbs

/// What one fact does to one sign.
enum Bulb: Hashable {
    case lit, out, empty

    init(_ rating: Rating?) {
        guard let rating else { self = .empty; return }
        self = rating.value < 0 ? .out : .lit
    }
}

struct BulbView: View {
    let bulb: Bulb
    var size: CGFloat = 16

    var body: some View {
        ZStack {
            switch bulb {
            case .lit:
                Circle()
                    .fill(RadialGradient(colors: [.white, Color(hex: "FFE88A"), Color(hex: "FFC22E")],
                                         center: .init(x: 0.4, y: 0.35), startRadius: 0, endRadius: size * 0.6))
                    .shadow(color: Color(hex: "FFD34D").opacity(0.9), radius: size * 0.35)
            case .out:
                Circle().fill(Color(hex: "35100E"))
                Circle().strokeBorder(Color(hex: "B98A7C"), lineWidth: 1.5)
                Path { p in
                    p.move(to: CGPoint(x: size * 0.3, y: size * 0.3))
                    p.addLine(to: CGPoint(x: size * 0.7, y: size * 0.7))
                }
                .stroke(Color(hex: "B98A7C"), lineWidth: 1.5)
            case .empty:
                Circle().strokeBorder(Theme.cream.opacity(0.9), style: StrokeStyle(lineWidth: 1.5, dash: [3, 2.5]))
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - The sign

/// A red panel in a yellow frame. `light` runs from 0, switched off, to 1.
struct SignBox<Content: View>: View {
    let light: Double
    var frame: CGFloat = 8
    var corner: CGFloat = 20
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity)
            .background {
                ZStack {
                    Theme.redOff
                    RadialGradient(colors: [Theme.redHot, Theme.red], center: .center, startRadius: 0, endRadius: 210)
                        .opacity(light)
                }
                .clipShape(RoundedRectangle(cornerRadius: corner - frame + 2, style: .continuous))
            }
            .overlay {
                RoundedRectangle(cornerRadius: corner - frame + 2, style: .continuous)
                    .strokeBorder(Theme.rim, lineWidth: 2)
            }
            .padding(frame)
            .background {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: "FFE27A"), Theme.yellow, Theme.orange],
                                         startPoint: .top, endPoint: .bottom))
                    .shadow(color: Color(hex: "00323F").opacity(0.45), radius: 0, y: 5)
                    .overlay {
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .strokeBorder(LinearGradient(colors: [.white.opacity(0.8), .clear], startPoint: .top, endPoint: .center),
                                          lineWidth: 1.5)
                    }
            }
    }
}

/// Letters that glow as far as the sign is lit.
struct SignLetters: View {
    let text: String
    let light: Double
    var size: CGFloat = 23

    var body: some View {
        Text(text)
            .font(.sign(size))
            .foregroundStyle(light > 0 ? Theme.cream : Color(hex: "EBCDBE"))
            .shadow(color: Color(hex: "FFB36B").opacity(light * 0.9), radius: 7)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Cards and buttons

extension View {
    func cueCard() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Theme.card)
                    .shadow(color: Color(hex: "00323F").opacity(0.35), radius: 0, y: 4)
            }
            .environment(\.colorScheme, .light)
    }

    func inkField() -> some View {
        padding(12)
            .foregroundStyle(Theme.ink)
            .tint(Theme.redInk)
            .background(Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.ink.opacity(0.4), lineWidth: 1))
            .environment(\.colorScheme, .light)
    }
}

/// The one yellow button on a screen.
struct BigButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.sign(20))
            .foregroundStyle(Theme.ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: "FFE27A"), Theme.yellow], startPoint: .top, endPoint: .bottom))
                    .shadow(color: Theme.rim.opacity(0.75), radius: 0, y: configuration.isPressed ? 1 : 5)
            }
            .offset(y: configuration.isPressed ? 4 : 0)
            .opacity(isEnabled ? 1 : 0.5)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// A quieter button. `onCard` swaps cream lines for ink.
struct LineButton: ButtonStyle {
    var onCard = false

    func makeBody(configuration: Configuration) -> some View {
        let color = onCard ? Theme.ink : Theme.cream
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(color.opacity(configuration.isPressed ? 0.2 : 0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(color.opacity(0.7), lineWidth: 1.5))
    }
}
