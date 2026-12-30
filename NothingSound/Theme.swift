import SwiftUI
import UIKit

// MARK: - Nothing-style theme (same scheme as Nothing Clock)

struct NTheme {
    let dark: Bool
    var bg: Color { dark ? Color.black : Color(red: 0.96, green: 0.96, blue: 0.95) }
    var surface: Color { dark ? Color(red: 0.09, green: 0.09, blue: 0.09) : Color.white }
    var surface2: Color { dark ? Color(red: 0.15, green: 0.15, blue: 0.15) : Color(red: 0.90, green: 0.90, blue: 0.89) }
    var text: Color { dark ? Color.white : Color.black }
    var muted: Color { dark ? Color(red: 0.55, green: 0.55, blue: 0.55) : Color(red: 0.45, green: 0.45, blue: 0.45) }
    var faint: Color { dark ? Color(red: 0.25, green: 0.25, blue: 0.25) : Color(red: 0.78, green: 0.78, blue: 0.77) }
    var line: Color { dark ? Color.white.opacity(0.12) : Color.black.opacity(0.10) }
    var red: Color { Color(red: 0.84, green: 0.09, blue: 0.13) } // Nothing red #D61721
    var onRed: Color { .white }
}

private struct NThemeKey: EnvironmentKey {
    static let defaultValue = NTheme(dark: true)
}

extension EnvironmentValues {
    var nTheme: NTheme {
        get { self[NThemeKey.self] }
        set { self[NThemeKey.self] = newValue }
    }
}

func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .medium) {
    UIImpactFeedbackGenerator(style: style).impactOccurred()
}
func hapticSuccess() {
    UINotificationFeedbackGenerator().notificationOccurred(.success)
}

// MARK: - Dot-matrix text (the signature Nothing glyph look)

enum DotFont {
    // 5x7 glyphs, '#' = lit dot
    static let glyphs: [Character: [String]] = [
        "0": [".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###."],
        "1": ["..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###."],
        "2": [".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"],
        "3": ["#####", "...#.", "..#..", "...#.", "....#", "#...#", ".###."],
        "4": ["...#.", "..##.", ".#.#.", "#..#.", "#####", "...#.", "...#."],
        "5": ["#####", "#....", "####.", "....#", "....#", "#...#", ".###."],
        "6": ["..#..", ".#...", "#....", "####.", "#...#", "#...#", ".###."],
        "7": ["#####", "....#", "...#.", "..#..", ".#...", ".#...", ".#..."],
        "8": [".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###."],
        "9": [".###.", "#...#", "#...#", ".####", "....#", "...#.", "..#.."],
        ":": [".....", "..#..", "..#..", ".....", "..#..", "..#..", "....."],
        ".": [".....", ".....", ".....", ".....", ".....", "..#..", "..#.."],
        "-": [".....", ".....", ".....", "#####", ".....", ".....", "....."],
        "+": [".....", "..#..", "..#..", "#####", "..#..", "..#..", "....."],
        "/": ["....#", "....#", "...#.", "..#..", ".#...", "#....", "#...."],
        " ": [".....", ".....", ".....", ".....", ".....", ".....", "....."],
        "A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
        "B": ["####.", "#...#", "#...#", "####.", "#...#", "#...#", "####."],
        "C": [".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."],
        "D": ["####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."],
        "E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
        "F": ["#####", "#....", "#....", "####.", "#....", "#....", "#...."],
        "G": [".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".###."],
        "H": ["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
        "I": [".###.", "..#..", "..#..", "..#..", "..#..", "..#..", ".###."],
        "J": ["..###", "...#.", "...#.", "...#.", "...#.", "#..#.", ".##.."],
        "K": ["#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#"],
        "L": ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
        "M": ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
        "N": ["#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#", "#...#"],
        "O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
        "P": ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
        "Q": [".###.", "#...#", "#...#", "#...#", "#.#.#", "#..#.", ".##.#"],
        "R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
        "S": [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
        "T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
        "U": ["#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
        "V": ["#...#", "#...#", "#...#", "#...#", "#...#", ".#.#.", "..#.."],
        "W": ["#...#", "#...#", "#...#", "#.#.#", "#.#.#", "##.##", "#...#"],
        "X": ["#...#", ".#.#.", "..#..", "..#..", "..#..", ".#.#.", "#...#"],
        "Y": ["#...#", "#...#", ".#.#.", "..#..", "..#..", "..#..", "..#.."],
        "Z": ["#####", "....#", "...#.", "..#..", ".#...", "#....", "#####"],
    ]

    static func rows(for ch: Character) -> [String] {
        glyphs[ch] ?? glyphs[" "]!
    }
}

/// Renders text as a dot matrix. `dot` is the diameter of one dot.
struct DotText: View {
    let text: String
    var dot: CGFloat = 5
    var color: Color = .white
    var dimColor: Color? = nil // unlit dots, very faint — the Nothing panel look
    var tracking: CGFloat = 1.6 // extra gap between glyphs, in dot units

    private var chars: [Character] { Array(text.uppercased()) }
    private var step: CGFloat { dot * 1.55 }
    private var glyphW: CGFloat { step * 4 + dot }
    private var width: CGFloat {
        guard !chars.isEmpty else { return 0 }
        return glyphW * CGFloat(chars.count) + step * tracking * CGFloat(chars.count - 1)
    }
    private var height: CGFloat { step * 6 + dot }

    var body: some View {
        Canvas { ctx, _ in
            for (i, ch) in chars.enumerated() {
                let rows = DotFont.rows(for: ch)
                let ox = CGFloat(i) * (glyphW + step * tracking)
                for (r, row) in rows.enumerated() {
                    for (c, cell) in row.enumerated() {
                        let x = ox + CGFloat(c) * step
                        let y = CGFloat(r) * step
                        let rect = CGRect(x: x, y: y, width: dot, height: dot)
                        if cell == "#" {
                            ctx.fill(Path(ellipseIn: rect), with: .color(color))
                        } else if let dim = dimColor {
                            ctx.fill(Path(ellipseIn: rect), with: .color(dim))
                        }
                    }
                }
            }
        }
        .frame(width: width, height: height)
        .accessibilityLabel(text)
    }
}

/// Auto-fitting dot text: picks the dot size so the text fits `maxWidth`.
struct FitDotText: View {
    let text: String
    var maxWidth: CGFloat
    var color: Color = .white
    var dimColor: Color? = nil

    private var dot: CGFloat {
        let n = max(1, text.count)
        let units = 7.2 * CGFloat(n) + 2.48 * CGFloat(n - 1)
        return maxWidth / units
    }

    var body: some View {
        DotText(text: text, dot: dot, color: color, dimColor: dimColor)
    }
}

// MARK: - Dotted progress ring (Glyph-style)

struct DotRing: View {
    var progress: Double // 0...1, lit portion
    var dots: Int = 60
    var color: Color = .white
    var dimColor: Color = Color.white.opacity(0.14)
    var redTip: Bool = true
    var red: Color = Color(red: 0.84, green: 0.09, blue: 0.13)

    var body: some View {
        Canvas { ctx, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) / 2 - 6
            let lit = Int((progress.clamped01 * Double(dots)).rounded())
            for i in 0..<dots {
                let angle = -Double.pi / 2 + Double(i) / Double(dots) * 2 * Double.pi
                let x = center.x + CGFloat(cos(angle)) * radius
                let y = center.y + CGFloat(sin(angle)) * radius
                let isTip = redTip && lit > 0 && i == lit - 1
                let d: CGFloat = isTip ? 9 : 6
                let rect = CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d)
                let c: Color = isTip ? red : (i < lit ? color : dimColor)
                ctx.fill(Path(ellipseIn: rect), with: .color(c))
            }
        }
    }
}

extension Double {
    var clamped01: Double { min(1, max(0, self)) }
}

// MARK: - Small components

struct SectionLabel: View {
    let text: String
    let theme: NTheme
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(theme.red).frame(width: 6, height: 6)
            Text(text.uppercased())
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .tracking(2)
                .foregroundStyle(theme.muted)
            Spacer()
        }
    }
}

/// Monospaced uppercase caption used all over the app.
struct MonoLabel: View {
    let text: String
    var size: CGFloat = 11
    var color: Color
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: size, weight: .semibold, design: .monospaced))
            .tracking(1.6)
            .foregroundStyle(color)
    }
}

struct PillButton: View {
    let title: String
    var icon: String? = nil
    var filled: Bool = false
    var red: Bool = false
    let theme: NTheme
    let action: () -> Void

    var body: some View {
        Button {
            haptic()
            action()
        } label: {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon).font(.system(size: 15, weight: .semibold)) }
                Text(title.uppercased())
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .tracking(1.5)
            }
            .foregroundStyle(filled ? (red ? theme.onRed : theme.bg) : theme.text)
            .padding(.horizontal, 22)
            .frame(height: 54)
            .frame(maxWidth: .infinity)
            .background(
                Capsule().fill(filled ? (red ? theme.red : theme.text) : theme.surface2)
            )
        }
        .buttonStyle(.plain)
    }
}

struct CircleIconButton: View {
    let icon: String
    var size: CGFloat = 44
    var filled: Bool = false
    var red: Bool = false
    var active: Bool = false // red glyph on surface2 (shuffle/repeat/like)
    let theme: NTheme
    let action: () -> Void

    var body: some View {
        Button {
            haptic(.light)
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(filled ? (red ? theme.onRed : theme.bg) : (active ? theme.red : theme.text))
                .frame(width: size, height: size)
                .background(Circle().fill(filled ? (red ? theme.red : theme.text) : theme.surface2))
        }
        .buttonStyle(.plain)
    }
}

/// Nothing-style toggle: pill track, dot knob, red when on.
struct NToggle: View {
    @Binding var isOn: Bool
    let theme: NTheme

    var body: some View {
        Button {
            haptic(.light)
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { isOn.toggle() }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? theme.red : theme.surface2)
                    .frame(width: 52, height: 30)
                Circle()
                    .fill(isOn ? Color.white : theme.muted)
                    .frame(width: 22, height: 22)
                    .padding(4)
            }
        }
        .buttonStyle(.plain)
        .accessibilityValue(isOn ? "Включено" : "Выключено")
    }
}

/// Dotted background texture, very subtle.
struct DotTexture: View {
    let theme: NTheme
    var body: some View {
        Canvas { ctx, size in
            let step: CGFloat = 22
            var y: CGFloat = step / 2
            while y < size.height {
                var x: CGFloat = step / 2
                while x < size.width {
                    let rect = CGRect(x: x - 1, y: y - 1, width: 2, height: 2)
                    ctx.fill(Path(ellipseIn: rect), with: .color(theme.faint.opacity(0.35)))
                    x += step
                }
                y += step
            }
        }
        .allowsHitTesting(false)
    }
}

/// App header: NOTHING•SOUND in dot matrix with a red dot.
struct AppHeader: View {
    let theme: NTheme
    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            DotText(text: "NOTHING", dot: 3.4, color: theme.text, dimColor: theme.faint.opacity(0.35))
            Circle().fill(theme.red).frame(width: 8, height: 8)
            DotText(text: "SOUND", dot: 3.4, color: theme.text, dimColor: theme.faint.opacity(0.35))
            Spacer()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Nothing Sound")
    }
}
