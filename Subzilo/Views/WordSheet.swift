import SwiftUI

struct WordSheet: View {
    enum Mode {
        case text, timing
    }

    let wordID: UUID
    let mode: Mode
    var onDone: () -> Void

    @Environment(AppState.self) private var app
    @State private var text = ""
    @State private var startMs = 0
    @State private var endMs = 0
    @State private var loaded = false
    @State private var dragBase: Int?
    @FocusState private var fieldFocused: Bool

    private var word: Word? {
        app.current?.phrases.flatMap(\.words).first { $0.id == wordID }
    }

    private var phrase: Phrase? {
        app.current?.phrases.first { $0.words.contains { $0.id == wordID } }
    }

    var body: some View {
        ZStack {
            Color(hex: 0x0D0E14).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                Capsule()
                    .fill(Color.white.opacity(0.22))
                    .frame(width: 38, height: 5)
                    .frame(maxWidth: .infinity)
                    .padding(.top, Space.xs)
                    .padding(.bottom, Space.s)

                HStack {
                    Text(mode == .text ? "Text" : "Timing")
                        .font(.app(21, .semibold))
                        .foregroundStyle(Ink.text)
                    Spacer()
                    Button("Done") { commitAndClose() }
                        .font(.app(12.5, .semibold))
                        .foregroundStyle(Color(hex: 0x0A0B10))
                        .padding(.horizontal, Space.s)
                        .frame(height: 32)
                        .background(Capsule().fill(Ink.text))
                        .disabled(mode == .text && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if mode == .text {
                    HStack(spacing: Space.xs) {
                        TextField("Word", text: $text)
                            .font(.app(18, .medium))
                            .foregroundStyle(Ink.text)
                            .focused($fieldFocused)
                            .submitLabel(.done)
                            .onSubmit { commitAndClose() }
                            .autocorrectionDisabled()
                            .padding(.horizontal, Space.s)
                            .frame(height: 50)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.06)))
                            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Ink.line, lineWidth: 1))

                        Button(role: .destructive) {
                            deleteWord()
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(Color(hex: 0xFF6B5A))
                                .frame(width: 50, height: 50)
                                .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: 0xFF6B5A).opacity(0.10)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Delete word")
                    }
                    .padding(.top, Space.s)
                    Spacer(minLength: 0)
                } else {
                    timingRow("Start", value: startMs, change: { delta in adjustStart(delta) })
                        .padding(.top, Space.xs)
                    timingRow("End", value: endMs, change: { delta in adjustEnd(delta) })
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, Space.margin)
            .padding(.bottom, Space.m)
        }
        .presentationDetents([.height(mode == .text ? 150 : 196)])
        .presentationDragIndicator(.hidden)
        .onAppear(perform: load)
    }

    private func timingRow(_ title: String, value: Int, change: @escaping (Int) -> Void) -> some View {
        HStack(spacing: Space.xs) {
            Text(title)
                .font(.app(11.5))
                .foregroundStyle(Ink.muted)
                .frame(width: 40, alignment: .leading)
            stepButton("−50") { change(-50) }
            scrubber(title, value: value, change: change)
            stepButton("+50") { change(50) }
        }
        .padding(.vertical, Space.xs)
    }

    /// Dragging sideways moves the time 2 ms per point, so a thumb's width of travel covers about a second.
    private func scrubber(_ title: String, value: Int, change: @escaping (Int) -> Void) -> some View {
        HStack(spacing: Space.xxs) {
            Image(systemName: "chevron.left")
            Text(TimeText.fine(app.current?.outputMs(value) ?? value))
                .font(.mono(13))
                .foregroundStyle(Ink.text)
                .frame(maxWidth: .infinity)
            Image(systemName: "chevron.right")
        }
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(Ink.dim)
        .padding(.horizontal, Space.s)
        .frame(height: 40)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(dragBase == nil ? 0.06 : 0.12)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Ink.line, lineWidth: 1))
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { drag in
                    let base = dragBase ?? value
                    if dragBase == nil { dragBase = value }
                    change(base + Int(drag.translation.width * 2) - value)
                }
                .onEnded { _ in dragBase = nil }
        )
        .sensoryFeedback(.selection, trigger: value / 50)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(TimeText.fine(app.current?.outputMs(value) ?? value))
        .accessibilityAdjustableAction { direction in
            change(direction == .increment ? 10 : -10)
        }
    }

    private func stepButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.mono(10))
                .foregroundStyle(Ink.text)
                .frame(width: 50, height: 40)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.07)))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Ink.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func load() {
        guard !loaded, let word else { return }
        loaded = true
        text = word.text
        if mode == .text { fieldFocused = true }
        startMs = word.startMs
        endMs = word.endMs
    }

    private var previousEnd: Int {
        guard let phrase,
              let index = phrase.words.firstIndex(where: { $0.id == wordID }),
              index > 0 else { return 0 }
        return phrase.words[index - 1].endMs
    }

    private var nextStart: Int {
        guard let phrase,
              let index = phrase.words.firstIndex(where: { $0.id == wordID }),
              index + 1 < phrase.words.count else { return app.current?.durationMs ?? endMs + 10 }
        return phrase.words[index + 1].startMs
    }

    private func adjustStart(_ delta: Int) {
        startMs = min(max(previousEnd, startMs + delta), endMs - 10)
    }

    private func adjustEnd(_ delta: Int) {
        endMs = max(min(nextStart, endMs + delta), startMs + 10)
    }

    private func commitAndClose() {
        if mode == .text {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            app.mutate { project in
                for phraseIndex in project.phrases.indices {
                    if let wordIndex = project.phrases[phraseIndex].words.firstIndex(where: { $0.id == wordID }) {
                        project.phrases[phraseIndex].words[wordIndex].text = trimmed
                        return
                    }
                }
            }
        } else {
            app.mutate { project in
                for phraseIndex in project.phrases.indices {
                    if let wordIndex = project.phrases[phraseIndex].words.firstIndex(where: { $0.id == wordID }) {
                        project.phrases[phraseIndex].words[wordIndex].startMs = startMs
                        project.phrases[phraseIndex].words[wordIndex].endMs = endMs
                        return
                    }
                }
            }
        }
        onDone()
    }

    private func deleteWord() {
        app.mutate { $0.deleteWord(wordID) }
        onDone()
    }
}
