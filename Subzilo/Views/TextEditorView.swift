import SwiftUI

/// Full-screen editor for one text layer, shown over the dimmed editor.
struct TextEditorView: View {
    let onDone: (TextLayer) -> Void
    let onDelete: () -> Void

    @State private var layer: TextLayer
    @State private var coloringFill = false
    @FocusState private var focused: Bool

    init(layer: TextLayer, onDone: @escaping (TextLayer) -> Void, onDelete: @escaping () -> Void) {
        _layer = State(initialValue: layer)
        self.onDone = onDone
        self.onDelete = onDelete
    }

    /// Screen points per canvas point, as if the frame filled the screen width.
    private let scale = UIScreen.main.bounds.width / 1080

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Spacer(minLength: Space.s)
            field
            Spacer(minLength: Space.s)
            controls
        }
        .padding(.horizontal, Space.margin)
        .padding(.bottom, Space.s)
        .presentationBackground(.ultraThinMaterial.opacity(0.9))
        .background(
            // Tapping anywhere off the field puts the keyboard away.
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture { focused = false }
        )
        .onAppear { focused = true }
    }

    private var topBar: some View {
        HStack(spacing: Space.xs) {
            barButton("trash", label: "Delete text", tint: Color(hex: 0xFF6B5A)) { onDelete() }
            Spacer()
            barButton(layer.align.icon, label: "Alignment") {
                layer.align = next(layer.align)
            }
            barButton(fillIcon, label: "Fill", active: layer.fill != .none) {
                layer.fill = next(layer.fill)
                coloringFill = layer.fill != .none
            }
            if focused {
                barButton("keyboard.chevron.compact.down", label: "Hide keyboard") { focused = false }
            }
            Button("Done") { onDone(layer) }
                .font(.app(13, .semibold))
                .foregroundStyle(Color(hex: 0x0A0B10))
                .padding(.horizontal, Space.m)
                .frame(height: 38)
                .background(Capsule().fill(Ink.text))
        }
        .padding(.top, Space.s)
    }

    private var fillIcon: String {
        switch layer.fill {
        case .none: "character"
        case .solid: "a.square.fill"
        case .soft: "a.square"
        }
    }

    private var field: some View {
        TextField("Text", text: $layer.text, axis: .vertical)
            .font(Font(layer.font.uiFont(layer.fontSize * scale)))
            .foregroundStyle(Color(hexString: layer.textHex))
            .multilineTextAlignment(layer.align.swiftUI.text)
            .lineLimit(1...8)
            .focused($focused)
            .autocorrectionDisabled()
            .tint(Ink.lime)
            .frame(width: textWidth)
            .textEffect(layer.effect, color: Color(hexString: layer.textHex), size: layer.fontSize * scale)
            .padding(.horizontal, layer.fill == .none ? 0 : layer.fontSize * scale * 0.32)
            .padding(.vertical, layer.fill == .none ? 0 : layer.fontSize * scale * 0.08)
            .background(
                RoundedRectangle(cornerRadius: layer.fontSize * scale * 0.24)
                    .fill(Color(hexString: layer.fillHex).opacity(layer.fill.alpha))
            )
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: layer.align.swiftUI.frame)
    }

    /// Width of the longest line as the export lays it out, so the fill hugs the text like on the video.
    private var textWidth: CGFloat {
        let layout = TextLayerLayout(layer, canvas: CaptionLayout.canvas)
        let lines = layout.lines.map(\.rect.width).max() ?? 0
        // The field wraps a little earlier than Core Text; the slack keeps its line breaks the same as the export.
        return max(lines * scale + 12, 24)
    }

    private var controls: some View {
        VStack(spacing: Space.s) {
            HStack(spacing: Space.s) {
                Image(systemName: "textformat.size.smaller")
                    .foregroundStyle(Ink.muted)
                Slider(value: $layer.fontSize, in: TextLayer.sizeRange)
                    .tint(Ink.lime)
                    .accessibilityLabel("Size")
                Image(systemName: "textformat.size.larger")
                    .foregroundStyle(Ink.muted)
            }

            HStack(spacing: Space.xs) {
                if layer.fill != .none {
                    Picker("Color of", selection: $coloringFill) {
                        Text("Text").tag(false)
                        Text("Fill").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 104)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.xs) {
                        ForEach(TextLayer.palette, id: \.self) { hex in
                            swatch(hex)
                        }
                        ColorPicker("Custom color", selection: customColor, supportsOpacity: false)
                            .labelsHidden()
                    }
                    .padding(.vertical, 2)
                }
            }

            HStack(spacing: Space.xs) {
                ForEach(CaptionEffect.allCases) { effect in
                    chip(effect.title, selected: layer.effect == effect) { layer.effect = effect }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.xs) {
                    ForEach(CaptionFont.allCases) { font in
                        chip(font.title, font: Font(font.uiFont(15)), selected: layer.font == font) { layer.font = font }
                    }
                }
            }
        }
    }

    private func chip(_ title: String, font: Font = .app(13, .semibold), selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(font)
                .foregroundStyle(selected ? Color(hex: 0x0A0B10) : Ink.text)
                .lineLimit(1)
                .padding(.horizontal, Space.s)
                .frame(height: 34)
                .background(Capsule().fill(selected ? Ink.text : Color.white.opacity(0.10)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var coloringText: Bool { !(coloringFill && layer.fill != .none) }

    private var customColor: Binding<Color> {
        Binding(
            get: { Color(hexString: coloringText ? layer.textHex : layer.fillHex) },
            set: { color in
                if coloringText { layer.textHex = color.hexString } else { layer.fillHex = color.hexString }
            }
        )
    }

    private func swatch(_ hex: String) -> some View {
        let current = coloringFill && layer.fill != .none ? layer.fillHex : layer.textHex
        let selected = current.caseInsensitiveCompare(hex) == .orderedSame
        return Button {
            if coloringFill && layer.fill != .none {
                layer.fillHex = hex
            } else {
                layer.textHex = hex
            }
        } label: {
            Circle()
                .fill(Color(hexString: hex))
                .frame(width: 28, height: 28)
                .overlay(Circle().strokeBorder(Color.white.opacity(selected ? 1 : 0.25), lineWidth: selected ? 2.5 : 1))
                .padding(2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(hex)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func barButton(_ icon: String, label: String, active: Bool = false, tint: Color = Ink.text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(active ? Ink.lime : tint)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Color.white.opacity(0.10)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func next<T: CaseIterable & Equatable>(_ value: T) -> T {
        let all = Array(T.allCases)
        let index = all.firstIndex(of: value) ?? 0
        return all[(index + 1) % all.count]
    }
}

private extension TextAlign {
    var swiftUI: (text: TextAlignment, frame: Alignment) {
        switch self {
        case .left: (.leading, .leading)
        case .center: (.center, .center)
        case .right: (.trailing, .trailing)
        }
    }
}

private extension View {
    /// The field's take on the exported text effect, so picking one shows straight away.
    @ViewBuilder
    func textEffect(_ effect: CaptionEffect, color: Color, size: CGFloat) -> some View {
        switch effect {
        case .none:
            self
        case .shadow:
            shadow(color: .black.opacity(0.85), radius: size * 0.11)
        case .outline:
            // Stacked hard shadows build a stroke around the glyphs, as close as SwiftUI gets to the export's Core Text stroke.
            let d = max(size * 0.07, 1)
            shadow(color: .black, radius: 0, x: d, y: 0)
                .shadow(color: .black, radius: 0, x: -d, y: 0)
                .shadow(color: .black, radius: 0, x: 0, y: d)
                .shadow(color: .black, radius: 0, x: 0, y: -d)
        case .glow:
            shadow(color: color.opacity(0.95), radius: size * 0.22)
                .shadow(color: color.opacity(0.6), radius: size * 0.11)
        }
    }
}
