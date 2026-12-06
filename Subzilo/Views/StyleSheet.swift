import SwiftUI

struct StyleSheet: View {
    @Binding var style: CaptionStyle
    @Environment(\.dismiss) private var dismiss

    static let palette = ["#FFFFFF", "#D4FF4F", "#FFE14F", "#FF7A3D", "#FF5FA2", "#59E3FF", "#0A0B10"]

    var body: some View {
        ZStack {
            Color(hex: 0x0D0E14).ignoresSafeArea()
            VStack(spacing: 0) {
                Capsule()
                    .fill(Color.white.opacity(0.22))
                    .frame(width: 38, height: 5)
                    .padding(.top, Space.xs)
                    .padding(.bottom, Space.s)

                header
                    .padding(.horizontal, Space.margin)
                    .padding(.bottom, Space.s)

                livePreview
                    .padding(.horizontal, Space.margin)
                    .padding(.bottom, Space.s)

                Divider().overlay(Color.white.opacity(0.06))

                ScrollView {
                    VStack(alignment: .leading, spacing: Space.l) {
                        presets
                            .padding(.top, Space.s)

                        VStack(alignment: .leading, spacing: Space.l) {
                            group("Font") {
                                fontPicker
                                sizeSlider
                            }
                            group("Text color") {
                                swatches(selection: $style.textHex)
                            }
                            group("Word highlight") {
                                FlowSegmented(options: CaptionHighlight.allCases, title: { $0.title }, selection: $style.highlight)
                                if style.highlight != .none && style.highlight != .reveal {
                                    swatches(selection: $style.colorHex)
                                }
                            }
                            group("Background") {
                                FlowSegmented(options: CaptionBackground.allCases, title: { $0.title }, selection: $style.background)
                            }
                            group("Effect") {
                                FlowSegmented(options: CaptionEffect.allCases, title: { $0.title }, selection: $style.effect)
                            }
                            group("Words on screen") {
                                FlowSegmented(options: [0, 1, 2, 3], title: { $0 == 0 ? "Phrase" : "\($0)" }, selection: $style.wordsAtOnce)
                            }
                            group("Letters") {
                                FlowSegmented(options: CaptionTextCase.allCases, title: { $0.title }, selection: $style.textCase)
                            }
                            group("Position") {
                                FlowSegmented(options: CaptionPosition.allCases, title: { $0.title }, selection: Binding(
                                    get: { style.position },
                                    set: { style.position = $0; style.center = nil }
                                ))
                            }
                        }
                        .padding(.horizontal, Space.margin)
                    }
                    .padding(.bottom, Space.xl)
                }
                .scrollIndicators(.hidden)
            }
        }
        .presentationDetents([.height(620), .large])
        .presentationDragIndicator(.hidden)
    }

    /// Stays above the scrolling controls and plays the sample sentence on a loop, so every change
    /// (highlight, words on screen, effect) is visible while it is made.
    private var livePreview: some View {
        TimelineView(.periodic(from: .now, by: 0.05)) { context in
            let cycle = 2000
            let ms = Int(context.date.timeIntervalSinceReferenceDate * 1000) % cycle
            CaptionSwatch(style: style, text: "Make every word count", aspect: 2.2, magnify: 1.35, currentMs: min(ms, 1199))
        }
        .frame(height: 150)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Ink.line, lineWidth: 1))
        .accessibilityHidden(true)
    }

    private var header: some View {
        HStack {
            Text("Style")
                .font(.app(21, .semibold))
                .foregroundStyle(Ink.text)
            Spacer()
            if style.isEdited {
                Button("Reset") { style.apply(style.preset) }
                    .font(.app(12.5, .medium))
                    .foregroundStyle(Ink.muted)
                    .padding(.horizontal, Space.s)
                    .frame(height: 32)
            }
            Button("Done") { dismiss() }
                .font(.app(12.5, .semibold))
                .foregroundStyle(Color(hex: 0x0A0B10))
                .padding(.horizontal, Space.s)
                .frame(height: 32)
                .background(Capsule().fill(Ink.text))
        }
    }

    private var presets: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Space.xs) {
                ForEach(CaptionPreset.allCases) { preset in
                    let selected = style.preset == preset
                    Button {
                        style.apply(preset)
                    } label: {
                        VStack(spacing: Space.xxs) {
                            CaptionSwatch(style: preset.style)
                                .frame(width: 76, height: 98)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(
                                    selected ? Ink.lime : Color.white.opacity(0.10),
                                    lineWidth: selected ? 1.5 : 1
                                ))
                            Text(selected && style.isEdited ? "\(preset.title) · edited" : preset.title)
                                .font(.app(9.5, selected ? .medium : .regular))
                                .foregroundStyle(selected ? Ink.lime : Ink.dim)
                                .lineLimit(1)
                                .frame(width: 76)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(preset.title)
                }
            }
            .padding(.horizontal, Space.margin)
        }
        .scrollIndicators(.hidden)
    }

    private var fontPicker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Space.xs) {
                ForEach(CaptionFont.allCases) { font in
                    let selected = style.font == font
                    Button {
                        style.font = font
                    } label: {
                        VStack(spacing: 2) {
                            Text("Aa")
                                .font(Font(font.uiFont(24)))
                                .foregroundStyle(selected ? Ink.lime : Ink.text)
                                .frame(height: 32)
                            Text(font.title)
                                .font(.app(9.5, selected ? .medium : .regular))
                                .foregroundStyle(selected ? Ink.lime : Ink.dim)
                                .lineLimit(1)
                        }
                        .frame(width: 68, height: 64)
                        .background(RoundedRectangle(cornerRadius: 14).fill(selected ? Ink.lime.opacity(0.10) : Color.white.opacity(0.05)))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(
                            selected ? Ink.lime.opacity(0.6) : Ink.line,
                            lineWidth: selected ? 1.5 : 1
                        ))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(font.title)
                }
            }
            .padding(.horizontal, Space.margin)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Space.margin)
    }

    private var sizeSlider: some View {
        HStack(spacing: Space.s) {
            Image(systemName: "textformat.size.smaller")
                .font(.system(size: 13))
                .foregroundStyle(Ink.dim)
            Slider(value: $style.fontSize, in: CaptionStyle.sizeRange, step: 2)
                .tint(Ink.lime)
            Image(systemName: "textformat.size.larger")
                .font(.system(size: 15))
                .foregroundStyle(Ink.dim)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Text size")
    }

    private func swatches(selection: Binding<String>) -> some View {
        HStack(spacing: 0) {
            ForEach(Self.palette, id: \.self) { hex in
                let selected = selection.wrappedValue.uppercased() == hex
                Button {
                    selection.wrappedValue = hex
                } label: {
                    Circle()
                        .fill(Color(hexString: hex))
                        .frame(width: 26, height: 26)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
                        .padding(3)
                        .overlay {
                            if selected {
                                Circle().strokeBorder(Ink.text, lineWidth: 2)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(hex)
            }
            ColorPicker(
                "Custom color",
                selection: Binding(
                    get: { Color(hexString: selection.wrappedValue) },
                    set: { selection.wrappedValue = $0.hexString }
                ),
                supportsOpacity: false
            )
            .labelsHidden()
            .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(title)
                .font(.app(13, .medium))
                .foregroundStyle(Ink.muted)
            content()
        }
    }
}

extension Color {
    var hexString: String {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(self).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let value = { (c: CGFloat) in Int((min(max(c, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", value(red), value(green), value(blue))
    }
}
