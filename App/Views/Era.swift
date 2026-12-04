import SwiftUI

/// The look of iOS in a given year. The story walks through the thread's years and each
/// chapter borrows the style of the iOS people were texting on at the time.
enum Era: String, Sendable, Codable {
    /// iPhone OS 1 – iOS 6 (2007–2012): pinstripes, glossy bars, Helvetica, embossed text.
    case classic
    /// iOS 7 – 10 (2013–2016): flat, white, ultra-thin type, blurred color.
    case flat
    /// iOS 11 – 12 (2017–2018): bold large titles, grouped cards.
    case bold
    /// iOS 13 (2019): the same, in the new dark mode.
    case boldDark
    /// iOS 14 – 18 (2020–2024): widgets, rounded type, vivid gradients.
    case widget
    /// iOS 26 (2025–): Liquid Glass.
    case glass

    static func of(year: Int) -> Era {
        switch year {
        case ...2012: .classic
        case 2013...2016: .flat
        case 2017...2018: .bold
        case 2019: .boldDark
        case 2020...2024: .widget
        default: .glass
        }
    }

    var isLight: Bool { [.classic, .flat, .bold].contains(self) }

    /// Text color on this era's background.
    var ink: Color {
        switch self {
        case .classic: Color(hex: 0x2B3340)
        case .flat: Color(hex: 0x111111)
        case .bold: .black
        case .boldDark, .widget, .glass: .white
        }
    }

    var secondaryInk: Color {
        switch self {
        case .classic: Color(hex: 0x4C566A)
        case .flat: Color(hex: 0x8E8E93)
        case .bold: Color(hex: 0x6D6D72)
        case .boldDark: Color(hex: 0x98989F)
        case .widget, .glass: .white.opacity(0.75)
        }
    }

    var accent: Color {
        switch self {
        case .classic: Color(hex: 0x2E6BC6)
        case .flat: Color(hex: 0xFF2A68)
        case .bold, .boldDark: Color(hex: 0x007AFF)
        case .widget, .glass: .white
        }
    }

    func display(_ size: CGFloat) -> Font {
        switch self {
        case .classic: .custom("HelveticaNeue-Bold", size: size)
        case .flat: .custom("HelveticaNeue-UltraLight", size: size * 1.15)
        case .bold, .boldDark: .system(size: size, weight: .heavy)
        case .widget: .system(size: size, weight: .black, design: .rounded)
        case .glass: .system(size: size, weight: .bold)
        }
    }

    func text(_ size: CGFloat, bold: Bool = false) -> Font {
        switch self {
        case .classic: .custom(bold ? "HelveticaNeue-Bold" : "HelveticaNeue", size: size)
        case .flat: .custom(bold ? "HelveticaNeue-Medium" : "HelveticaNeue-Light", size: size)
        case .bold, .boldDark, .glass: .system(size: size, weight: bold ? .semibold : .regular)
        case .widget: .system(size: size, weight: bold ? .heavy : .semibold, design: .rounded)
        }
    }
}

private struct EraKey: EnvironmentKey { static let defaultValue = Era.widget }
private struct StaticRenderKey: EnvironmentKey { static let defaultValue = false }

/// Who sent what, for captions on context messages.
struct SenderDirectory {
    var names: [String: String] = [:]
    var fallback = "Them"
    var photos: [String: Data] = [:]
    /// For one-on-one threads (and older wraps): the friend's photo from the first page.
    var fallbackPhoto: Data?
    func name(for m: ChatMessage) -> String { m.isFromMe ? "You" : names[m.sender] ?? fallback }
    func photo(for m: ChatMessage) -> Data? { photos[m.sender] ?? (names.count <= 1 ? fallbackPhoto : nil) }
}
private struct SenderDirectoryKey: EnvironmentKey { static let defaultValue = SenderDirectory() }

extension EnvironmentValues {
    var era: Era {
        get { self[EraKey.self] }
        set { self[EraKey.self] = newValue }
    }

    var senders: SenderDirectory {
        get { self[SenderDirectoryKey.self] }
        set { self[SenderDirectoryKey.self] = newValue }
    }

    /// True when a card is being rendered to an image: animations start in their final state.
    var staticRender: Bool {
        get { self[StaticRenderKey.self] }
        set { self[StaticRenderKey.self] = newValue }
    }
}

// MARK: - Backgrounds

struct EraBackground: View {
    let era: Era
    let palette: Palette
    var title: String?

    var body: some View {
        switch era {
        case .classic:
            Pinstripes()
                .overlay(alignment: .top) { if let title { GlossyBar(title: title).padding(.top, 116) } }
                .ignoresSafeArea()
        case .flat:
            ZStack {
                Color.white
                Circle().fill(palette.colors[0].opacity(0.35)).frame(width: 420).blur(radius: 120).offset(x: -140, y: -260)
                Circle().fill(palette.colors[2].opacity(0.35)).frame(width: 420).blur(radius: 120).offset(x: 160, y: 320)
            }
            .clipped()
            .ignoresSafeArea()
        case .bold:
            Color(hex: 0xF2F2F7).ignoresSafeArea()
        case .boldDark:
            Color.black.ignoresSafeArea()
        case .widget, .glass:
            GradientBackground(palette: palette)
        }
    }
}

/// The vertical pinstripes behind grouped tables in iPhone OS.
struct Pinstripes: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: 0xC5CCD4)))
            var x: CGFloat = 0
            while x < size.width {
                ctx.fill(Path(CGRect(x: x, y: 0, width: 3, height: size.height)), with: .color(Color(hex: 0xCBD2D8)))
                x += 7
            }
        }
    }
}

/// A glossy blue-gray navigation bar, as in the iPhone OS era.
struct GlossyBar: View {
    let title: String

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0xB2BFD0), Color(hex: 0x8A9CB5), Color(hex: 0x6E84A3), Color(hex: 0x6D83A1)],
                           startPoint: .top, endPoint: .bottom)
            VStack(spacing: 0) {
                Color.white.opacity(0.45).frame(height: 1)
                Spacer()
                Color(hex: 0x2D3642).frame(height: 1)
            }
            Text(title)
                .font(.custom("HelveticaNeue-Bold", size: 20))
                .foregroundStyle(.white)
                .shadow(color: Color(hex: 0x3B4A5E), radius: 0, x: 0, y: -1)
        }
        .frame(height: 44)
        .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
    }
}

// MARK: - Panels

struct EraPanel: ViewModifier {
    @Environment(\.era) private var era
    var radius: CGFloat?

    func body(content: Content) -> some View {
        switch era {
        case .classic:
            content
                .background {
                    RoundedRectangle(cornerRadius: radius ?? 10)
                        .fill(LinearGradient(colors: [.white, Color(hex: 0xF4F4F4)], startPoint: .top, endPoint: .bottom))
                        .overlay(RoundedRectangle(cornerRadius: radius ?? 10).stroke(Color(hex: 0xA5ABB3), lineWidth: 1))
                        .shadow(color: .white.opacity(0.8), radius: 0, y: 1)
                }
        case .flat:
            content.background(Color.white.opacity(0.78), in: .rect(cornerRadius: radius ?? 6))
        case .bold:
            content.background(Color.white, in: .rect(cornerRadius: radius ?? 13))
                .shadow(color: .black.opacity(0.06), radius: 8, y: 2)
        case .boldDark:
            content.background(Color(hex: 0x1C1C1E), in: .rect(cornerRadius: radius ?? 13))
        case .widget:
            content.background(Color.white.opacity(0.18), in: .rect(cornerRadius: radius ?? 22))
        case .glass:
            if #available(iOS 26.0, macOS 26.0, *) {
                content.glassEffect(.regular, in: .rect(cornerRadius: radius ?? 26))
            } else {
                content.background(.ultraThinMaterial, in: .rect(cornerRadius: radius ?? 26))
            }
        }
    }
}

extension View {
    func eraPanel(radius: CGFloat? = nil) -> some View { modifier(EraPanel(radius: radius)) }

    /// iPhone OS text was letterpressed: a one-pixel white shadow below dark type.
    @ViewBuilder func eraEmboss(_ era: Era) -> some View {
        if era == .classic { shadow(color: .white.opacity(0.8), radius: 0, x: 0, y: 1) } else { self }
    }
}
