import SwiftUI
import UIKit

enum Ink {
    static let bg = Color(hex: 0x05060A)
    static let lime = Color(hex: 0xD4FF4F)
    static let blue = Color(hex: 0x5868FF)
    static let text = Color(hex: 0xF4F5FA)
    static let muted = Color.white.opacity(0.60)
    static let dim = Color.white.opacity(0.36)
    static let line = Color.white.opacity(0.10)
    static let canvas = Color(hex: 0x0A0B10)
}

/// Spacing scale. Gaps and insets use these values only.
enum Space {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let s: CGFloat = 12
    static let m: CGFloat = 16
    static let l: CGFloat = 24
    static let xl: CGFloat = 32
    /// Horizontal screen edge.
    static let margin: CGFloat = 20
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }

    init(hexString: String) {
        let clean = hexString.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        self.init(hex: UInt32(clean, radix: 16) ?? 0xD4FF4F)
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    convenience init(hexString: String) {
        let clean = hexString.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        self.init(hex: UInt32(clean, radix: 16) ?? 0xD4FF4F)
    }
}

extension Font {
    static func app(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom("Geist-Regular", size: size).weight(weight)
    }

    static func mono(_ size: CGFloat) -> Font {
        .custom("GeistMono-Regular", size: size)
    }

    static func serif(_ size: CGFloat) -> Font {
        .custom("InstrumentSerif-Italic", size: size)
    }
}

struct ScreenBackground: View {
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Ink.bg
                Circle()
                    .fill(RadialGradient(colors: [Ink.lime.opacity(0.18), .clear], center: .center, startRadius: 0, endRadius: geo.size.width * 0.52))
                    .frame(width: geo.size.width * 1.1, height: geo.size.width * 1.1)
                    .blur(radius: 55)
                    .offset(x: -geo.size.width * 0.30, y: -geo.size.height * 0.30)
                Circle()
                    .fill(RadialGradient(colors: [Ink.blue.opacity(0.38), .clear], center: .center, startRadius: 0, endRadius: geo.size.width * 0.62))
                    .frame(width: geo.size.width * 1.25, height: geo.size.width * 1.25)
                    .blur(radius: 70)
                    .offset(x: geo.size.width * 0.36, y: geo.size.height * 0.34)
            }
        }
        .ignoresSafeArea()
    }
}

struct GlassSurface: ViewModifier {
    var radius: CGFloat = 28

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                shape.fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.105), Color.white.opacity(0.035)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }
            .overlay { shape.strokeBorder(Ink.line, lineWidth: 1) }
    }
}

extension View {
    func glassCard(_ radius: CGFloat = 28) -> some View {
        modifier(GlassSurface(radius: radius))
    }
}

struct PrimaryCapsuleStyle: ButtonStyle {
    var height: CGFloat = 50

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(15, .semibold))
            .foregroundStyle(Color(hex: 0x0A0B10))
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(Capsule().fill(Ink.text))
            .shadow(color: .white.opacity(0.18), radius: 18, y: 6)
            .opacity(configuration.isPressed ? 0.86 : 1)
    }
}

struct GhostCapsuleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(13, .medium))
            .foregroundStyle(Ink.text)
            .padding(.horizontal, 16)
            .frame(height: 44)
            .background(Capsule().fill(Color.white.opacity(0.08)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct IconCircle: View {
    let systemName: String
    var size: CGFloat = 38
    var label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Ink.text)
                .frame(width: size, height: size)
                .background(Circle().fill(Color.white.opacity(0.07)))
                .overlay(Circle().strokeBorder(Ink.line, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct MonoLabel: View {
    var text: String
    var body: some View {
        Text(text.uppercased())
            .font(.mono(9.5))
            .tracking(1.1)
            .foregroundStyle(Ink.dim)
    }
}

struct StepFlow: View {
    var active: Int
    var total: Int = 5

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<total, id: \.self) { index in
                Capsule()
                    .fill(index < active ? Ink.lime : Color.white.opacity(0.13))
                    .frame(height: 3)
            }
        }
        .frame(width: 104)
        .accessibilityLabel("Step \(active) of \(total)")
    }
}

struct Wordmark: View {
    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            Text("subzilo")
                .font(.app(23, .semibold))
                .tracking(-1.0)
                .foregroundStyle(Ink.text)
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Ink.lime)
                .frame(width: 7, height: 7)
                .padding(.top, 4)
        }
        .accessibilityLabel("Subzilo")
    }
}

struct FlowHeader: View {
    var active: Int
    var onBack: (() -> Void)?
    var trailing: String?
    var onTrailing: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            if let onBack {
                IconCircle(systemName: "chevron.left", size: 38, label: "Back", action: onBack)
            } else {
                Color.clear.frame(width: 38, height: 38)
            }
            Spacer(minLength: 0)
            StepFlow(active: active)
            Spacer(minLength: 0)
            if let trailing, let onTrailing {
                Button(trailing.uppercased(), action: onTrailing)
                    .font(.mono(9.5))
                    .tracking(1.1)
                    .foregroundStyle(Ink.dim)
                    .frame(width: 38, alignment: .trailing)
            } else {
                Color.clear.frame(width: 38, height: 38)
            }
        }
        .frame(height: 44)
    }
}

struct PillBadge: View {
    var text: String
    var tint: Color = Ink.lime
    var filled: Bool = true

    var body: some View {
        Text(text.uppercased())
            .font(.app(9, .semibold))
            .tracking(0.5)
            .foregroundStyle(filled ? Color(hex: 0x0A0B10) : tint)
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background(Capsule().fill(filled ? tint : Color.white.opacity(0.07)))
    }
}

func fileSize(_ bytes: Int) -> String {
    let mb = Double(max(0, bytes)) / 1_000_000
    if mb < 1 { return String(format: "%.0f KB", mb * 1000) }
    if mb >= 1000 {
        return String(format: "%.1f GB", mb / 1000)
    }
    return String(format: "%.0f MB", mb)
}

func speedText(_ bytesPerSecond: Double) -> String {
    guard bytesPerSecond > 0 else { return "—" }
    if bytesPerSecond < 1_000_000 { return String(format: "%.0f KB/s", bytesPerSecond / 1000) }
    return "\(fileSize(Int(bytesPerSecond)))/s"
}
