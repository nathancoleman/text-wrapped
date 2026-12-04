import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

struct Palette: Hashable {
    let colors: [Color]
    let ink: Color

    static let sunset = Palette(colors: [Color(hex: 0xFF2E63), Color(hex: 0xFF7A2F), Color(hex: 0xFFD23F)], ink: Color(hex: 0x1A0710))
    static let electric = Palette(colors: [Color(hex: 0x2B12FF), Color(hex: 0x8A2BE2), Color(hex: 0xFF2EC4)], ink: .white)
    static let lime = Palette(colors: [Color(hex: 0x053B2A), Color(hex: 0x14B85A), Color(hex: 0xC6FF3D)], ink: .white)
    static let ocean = Palette(colors: [Color(hex: 0x021A33), Color(hex: 0x0468BF), Color(hex: 0x3DE0FF)], ink: .white)
    static let candy = Palette(colors: [Color(hex: 0xFFA3DD), Color(hex: 0xB89BFF), Color(hex: 0x8BE0FF)], ink: Color(hex: 0x1B0B2E))
    static let ember = Palette(colors: [Color(hex: 0x1F0700), Color(hex: 0xC2410C), Color(hex: 0xFDBA74)], ink: .white)
    static let midnight = Palette(colors: [Color(hex: 0x07071F), Color(hex: 0x2A1B6B), Color(hex: 0x7C3AED)], ink: .white)
    static let mint = Palette(colors: [Color(hex: 0xB8FFE4), Color(hex: 0x5EEAD4), Color(hex: 0x38BDF8)], ink: Color(hex: 0x032027))
}

struct GradientBackground: View {
    let palette: Palette
    var animated = true
    @State private var drift = false

    var body: some View {
        // Circles live in an overlay so their size never widens the parent layout.
        LinearGradient(colors: palette.colors, startPoint: .topLeading, endPoint: .bottomTrailing).overlay {
            Circle()
                .fill(palette.colors[2].opacity(0.75))
                .frame(width: 440)
                .blur(radius: 90)
                .offset(x: drift ? 150 : -110, y: drift ? -280 : -140)
            Circle()
                .fill(palette.colors[0].opacity(0.8))
                .frame(width: 400)
                .blur(radius: 100)
                .offset(x: drift ? -160 : 120, y: drift ? 320 : 200)
        }
        .clipped()
        .ignoresSafeArea()
        .onAppear {
            guard animated else { return }
            withAnimation(.easeInOut(duration: 7).repeatForever(autoreverses: true)) { drift.toggle() }
        }
    }
}

struct Reveal: ViewModifier {
    let delay: Double
    @Environment(\.staticRender) private var staticRender
    @State private var appeared = false

    func body(content: Content) -> some View {
        let shown = appeared || staticRender
        return content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 28)
            .blur(radius: shown ? 0 : 8)
            .onAppear {
                withAnimation(.spring(response: 0.7, dampingFraction: 0.82).delay(delay)) { appeared = true }
            }
    }
}

extension View {
    func reveal(_ delay: Double = 0) -> some View { modifier(Reveal(delay: delay)) }
}

/// A number that counts up from zero when it appears.
struct CountUp: View {
    let value: Int
    var delay: Double = 0.2
    @Environment(\.staticRender) private var staticRender
    @State private var shown: Double = 0

    var body: some View {
        CountingText(value: staticRender ? Double(value) : shown)
            .onAppear {
                withAnimation(.easeOut(duration: 1.4).delay(delay)) { shown = Double(value) }
            }
    }
}

private struct CountingText: View, Animatable {
    var value: Double
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View { Text(Int(value.rounded()).formatted()).monospacedDigit() }
}

extension Font {
    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .black, design: .rounded) }
    static func label(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font { .system(size: size, weight: weight, design: .rounded) }
}

struct PillButtonStyle: ButtonStyle {
    let filled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.label(18, .heavy))
            .padding(.vertical, 18)
            .padding(.horizontal, 24)
            .foregroundStyle(filled ? Color(hex: 0x1B0B2E) : .white)
            .background {
                Capsule().fill(filled ? AnyShapeStyle(.white) : AnyShapeStyle(.white.opacity(0.16)))
            }
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

enum Format {
    static func duration(_ t: TimeInterval) -> String {
        if t < 60 { return "\(Int(t)) sec" }
        if t < 3600 { return "\(Int(t / 60)) min" }
        let hours = t / 3600
        if hours >= 48 {
            let days = hours / 24
            return days < 10 ? String(format: "%.1f days", days) : "\(Int(days)) days"
        }
        return hours < 10 ? String(format: "%.1f hr", hours) : "\(Int(hours)) hr"
    }

    static func hour(_ h: Int) -> String {
        let suffix = h < 12 ? "AM" : "PM"
        let twelve = h % 12 == 0 ? 12 : h % 12
        return "\(twelve) \(suffix)"
    }

    static func shortHour(_ h: Int) -> String {
        let twelve = h % 12 == 0 ? 12 : h % 12
        return "\(twelve)\(h < 12 ? "a" : "p")"
    }

    static let weekdays = Calendar.current.weekdaySymbols
    static let shortWeekdays = Calendar.current.veryShortWeekdaySymbols

    static func longDate(_ d: Date) -> String { d.formatted(.dateTime.month(.wide).day().year()) }
    static func monthYear(_ d: Date) -> String { d.formatted(.dateTime.month(.wide).year()) }
    static func shortDate(_ d: Date) -> String { d.formatted(.dateTime.month(.abbreviated).day().year()) }

    static func percent(_ part: Int, of whole: Int) -> Int {
        whole == 0 ? 0 : Int((Double(part) / Double(whole) * 100).rounded())
    }
}

#if os(iOS)
import UIKit
typealias PlatformImage = UIImage
extension Image { init(platformImage: PlatformImage) { self.init(uiImage: platformImage) } }
#else
import AppKit
typealias PlatformImage = NSImage
extension Image { init(platformImage: PlatformImage) { self.init(nsImage: platformImage) } }
#endif
