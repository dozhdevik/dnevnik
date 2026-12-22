import SwiftUI

enum GradeTheme {
    static func color(forTier tier: Int) -> Color {
        switch tier {
        case 5: return Color(red: 0.14, green: 0.78, blue: 0.44) // emerald green
        case 4: return Color(red: 0.16, green: 0.62, blue: 0.98) // crisp blue
        case 3: return Color(red: 0.96, green: 0.62, blue: 0.14) // warm amber
        case 2: return Color(red: 0.95, green: 0.30, blue: 0.32) // coral red
        default: return Color.secondary
        }
    }

    static func color(forValue raw: String, scale: GradeScale) -> Color {
        guard let v = scale.numericValue(of: raw) else { return .secondary }
        return color(forTier: scale.tier(of: Double(v)))
    }
}

/// Subtle, living ambient backdrop so Liquid Glass refracts real depth & color in both Light and Dark mode.
struct AmbientGlassBackdrop: View {
    let accent: Color
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            (colorScheme == .dark
                ? Color(red: 0.04, green: 0.05, blue: 0.09)
                : Color(red: 0.94, green: 0.96, blue: 0.99))
            .ignoresSafeArea()

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height

                Circle()
                    .fill(accent.opacity(colorScheme == .dark ? 0.30 : 0.22))
                    .frame(width: w * 0.95, height: w * 0.95)
                    .blur(radius: 90)
                    .offset(x: -w * 0.28, y: -h * 0.14)

                Circle()
                    .fill(Color.cyan.opacity(colorScheme == .dark ? 0.18 : 0.16))
                    .frame(width: w * 0.8, height: w * 0.8)
                    .blur(radius: 95)
                    .offset(x: w * 0.42, y: h * 0.18)

                Circle()
                    .fill(Color.purple.opacity(colorScheme == .dark ? 0.18 : 0.12))
                    .frame(width: w * 0.85, height: w * 0.85)
                    .blur(radius: 100)
                    .offset(x: -w * 0.15, y: h * 0.58)
            }
            .ignoresSafeArea()
        }
        .allowsHitTesting(false)
    }
}
