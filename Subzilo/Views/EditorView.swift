import SwiftUI
import AVFoundation

private enum EditorSheet: String, Identifiable {
    case style, text, timing, export, guide
    var id: String { rawValue }
}

struct EditorView: View {
    let projectID: UUID
    @Environment(AppState.self) private var app
    @State private var clock: PlayerClock?
    @State private var sourceURL: URL?
    @State private var selectedWordID: UUID?
    @State private var sheet: EditorSheet?
    @State private var safe = false
    @State private var loaded = false
    @State private var dragCenter: CaptionCenter?
    @State private var dragStart: CaptionCenter?
    @State private var dragBlockHeight = 0.0
    @State private var snap = Snap()
    @State private var coloring = false
    @State private var previewSize: CGSize = .zero
    @State private var scrubbing = false
    @State private var resumeAfterScrub = false
    @State private var trimming = false
    /// Segment whose edge is being dragged, committed on release.
    @State private var segmentDraft: (index: Int, range: ClipRange)?
    @State private var selectedSegment = 0
    @State private var menuWidth: CGFloat = 0
    @State private var textDraft: TextLayer?
    /// Timing of the text bar being dragged on the timeline, committed on release.
    @State private var trackDrag: (id: UUID, start: Int?, end: Int?)?
    /// Text layer being dragged; nil while dragging the captions.
    @State private var dragTextID: UUID?
    /// Text layer being pinched or twisted, with the live scale and turn since the gesture began.
    @State private var transform: (id: UUID, scale: Double, rotation: Double)?
    @AppStorage("subzilo.editorGuideSeen") private var guideSeen = false

    private var project: Project? {
        app.current?.id == projectID ? app.current : nil
    }

    var body: some View {
        ZStack {
            ScreenBackground()
            if let project {
                VStack(spacing: Space.s) {
                    header(project)
                    preview(project)
                    timeline(project)
                    tools
                    presets(project)
                }
                .padding(.horizontal, Space.margin)
                .padding(.bottom, Space.m)
            } else {
                ProgressView().tint(Ink.lime)
            }
        }
        .ignoresSafeArea(.keyboard)
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
        .onDisappear {
            clock?.remove()
            app.saveNow()
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .style:
                StyleSheet(
                    style: Binding(
                        get: { app.current?.style ?? CaptionStyle() },
                        set: { value in app.mutate { $0.style = value } }
                    )
                )
            case .text, .timing:
                WordSheet(
                    wordID: selectedWordID ?? UUID(),
                    mode: sheet == .text ? .text : .timing,
                    onDone: {
                        self.sheet = nil
                        if let id = selectedWordID, project?.locate(id) == nil { selectedWordID = nil }
                    }
                )
            case .export:
                if let project, let sourceURL {
                    ExportSheet(project: project, sourceURL: sourceURL) { self.sheet = nil }
                }
            case .guide:
                EditorGuide { self.sheet = nil }
            }
        }
        .fullScreenCover(item: $textDraft) { draft in
            TextEditorView(
                layer: draft,
                onDone: { layer in
                    saveText(layer)
                    textDraft = nil
                },
                onDelete: {
                    app.mutate { $0.texts?.removeAll { $0.id == draft.id } }
                    textDraft = nil
                }
            )
        }
    }

    private func header(_ project: Project) -> some View {
        HStack(spacing: Space.s) {
            IconCircle(systemName: "chevron.left", label: "Back") {
                app.saveNow()
                app.pop()
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(project.title)
                    .font(.app(14, .semibold))
                    .foregroundStyle(Ink.text)
                    .lineLimit(1)
                MonoLabel(text: TimeText.short(project.clipDurationMs))
            }
            Spacer()
            IconCircle(systemName: "questionmark", label: "How the editor works") {
                clock?.pause()
                sheet = .guide
            }
            Button("Export") {
                clock?.pause()
                sheet = .export
            }
            .disabled(sourceURL == nil)
                .font(.app(13, .semibold))
                .foregroundStyle(Color(hex: 0x0A0B10))
                .padding(.horizontal, Space.m)
                .frame(height: 34)
                .background(Capsule().fill(Ink.text))
        }
        .frame(height: 44)
    }

    private func preview(_ project: Project) -> some View {
        ZStack {
            if let clock {
                PlayerLayerView(player: clock.player)
            } else {
                LinearGradient(colors: [Color(hex: 0x1A2134), Color(hex: 0x07080D)], startPoint: .top, endPoint: .bottom)
            }

            CaptionOverlay(
                phrases: project.trimmedPhrases(shifted: false),
                style: previewStyle(project),
                language: project.language,
                currentMs: clock?.currentMs ?? 0
            )

            TextLayersOverlay(texts: previewTexts(project))

            if dragCenter != nil {
                SafeGuides().opacity(0.6)
                alignmentGuides
            }

            if safe {
                SafeGuides()
                VStack {
                    HStack {
                        HStack(spacing: Space.xs) {
                            Circle().fill(Ink.lime).frame(width: 5, height: 5)
                            Text("SAFE ZONES")
                                .font(.mono(8))
                                .tracking(0.8)
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        .padding(.horizontal, Space.xs)
                        .frame(height: 24)
                        .background(Capsule().fill(Color.black.opacity(0.55)))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                        Spacer()
                    }
                    Spacer()
                }
                .padding(Space.xs)
            }
        }
        .aspectRatio(9.0 / 16.0, contentMode: .fit)
        .frame(maxHeight: 372)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
        .shadow(color: Ink.blue.opacity(0.22), radius: 26, y: 8)
        .contentShape(RoundedRectangle(cornerRadius: 26))
        .onGeometryChange(for: CGSize.self) { $0.size } action: { previewSize = $0 }
        .onTapGesture { location in
            if let layer = textLayer(at: location, in: project) {
                clock?.pause()
                textDraft = layer
            } else {
                clock?.toggle()
            }
        }
        .gesture(captionDrag(project))
        .simultaneousGesture(textTransform(project))
        .sensoryFeedback(.impact(weight: .light), trigger: snap) { old, new in new.engages(after: old) }
    }

    /// Which alignment lines the dragged caption is snapped to.
    private struct Snap: Equatable {
        var vertical = false
        /// Fraction of the frame height where a horizontal guide is drawn.
        var horizontal: Double?

        func engages(after old: Snap) -> Bool {
            (vertical && !old.vertical) || (horizontal != nil && horizontal != old.horizontal)
        }
    }

    private var alignmentGuides: some View {
        GeometryReader { geo in
            Path { path in
                if snap.vertical {
                    path.move(to: CGPoint(x: geo.size.width / 2, y: 0))
                    path.addLine(to: CGPoint(x: geo.size.width / 2, y: geo.size.height))
                }
                if let y = snap.horizontal {
                    path.move(to: CGPoint(x: 0, y: geo.size.height * y))
                    path.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height * y))
                }
            }
            .stroke(Ink.lime, lineWidth: 1)
        }
        .allowsHitTesting(false)
    }

    private func previewStyle(_ project: Project) -> CaptionStyle {
        var style = project.style
        if dragTextID == nil, let dragCenter { style.center = dragCenter }
        return style
    }

    /// Text layers as drawn now: only those on screen at the playhead, the dragged one at its drag position, the one open in the editor hidden.
    private func previewTexts(_ project: Project) -> [TextLayer] {
        let ms = project.outputMs(clock?.currentMs ?? 0)
        return (project.texts ?? []).compactMap { layer in
            guard layer.id != textDraft?.id, layer.isVisible(at: ms) || layer.id == dragTextID || layer.id == transform?.id else { return nil }
            var layer = layer
            if layer.id == dragTextID, let dragCenter { layer.center = dragCenter }
            if let transform, transform.id == layer.id { apply(transform, to: &layer) }
            return layer
        }
    }

    /// Topmost text layer under a point of the preview.
    private func textLayer(at point: CGPoint, in project: Project) -> TextLayer? {
        guard previewSize.width > 0 else { return nil }
        let canvas = CaptionLayout.canvas
        let location = CGPoint(x: point.x / previewSize.width * canvas.width, y: point.y / previewSize.height * canvas.height)
        let ms = project.outputMs(clock?.currentMs ?? 0)
        return (project.texts ?? []).last { layer in
            !layer.isEmpty && layer.isVisible(at: ms) && layer.contains(location, canvas: canvas, slop: 24)
        }
    }

    /// Two-finger pinch scales and twist turns the text under the fingers, like other video editors.
    private func textTransform(_ project: Project) -> some Gesture {
        MagnifyGesture(minimumScaleDelta: 0.01)
            .simultaneously(with: RotateGesture(minimumAngleDelta: .degrees(1)))
            .onChanged { value in
                let location = value.first?.startLocation ?? value.second?.startLocation
                if transform == nil {
                    guard let location, let layer = textLayer(at: location, in: project) else { return }
                    clock?.pause()
                    transform = (layer.id, 1, 0)
                }
                transform?.scale = value.first.map { Double($0.magnification) } ?? 1
                transform?.rotation = value.second?.rotation.radians ?? 0
            }
            .onEnded { _ in
                guard let transform else { return }
                app.mutate { project in
                    if let index = project.texts?.firstIndex(where: { $0.id == transform.id }), var layer = project.texts?[index] {
                        apply(transform, to: &layer)
                        project.texts?[index] = layer
                    }
                }
                self.transform = nil
            }
    }

    private func apply(_ transform: (id: UUID, scale: Double, rotation: Double), to layer: inout TextLayer) {
        layer.fontSize = min(max(layer.fontSize * transform.scale, TextLayer.sizeRange.lowerBound), TextLayer.sizeRange.upperBound)
        var angle = (layer.rotation ?? 0) + transform.rotation
        angle = atan2(sin(angle), cos(angle))
        // Within 3° of upright snaps straight, the way other editors settle a near-level title.
        layer.rotation = abs(angle) < .pi / 60 ? nil : angle
    }

    private func saveText(_ layer: TextLayer) {
        app.mutate { project in
            var texts = project.texts ?? []
            if let index = texts.firstIndex(where: { $0.id == layer.id }) {
                if layer.isEmpty { texts.remove(at: index) } else { texts[index] = layer }
            } else if !layer.isEmpty {
                texts.append(layer)
            }
            project.texts = texts
        }
    }

    private func captionDrag(_ project: Project) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                guard previewSize.width > 0 else { return }
                if dragStart == nil {
                    if let layer = textLayer(at: value.startLocation, in: project) {
                        dragTextID = layer.id
                        dragStart = layer.center
                        dragBlockHeight = TextLayerLayout(layer, canvas: CaptionLayout.canvas).rect.height / CaptionLayout.canvas.height
                    } else {
                        dragStart = currentCenter(project)
                        dragBlockHeight = blockHeight(project)
                    }
                }
                guard let start = dragStart else { return }
                var x = min(max(start.x + value.translation.width / previewSize.width, 0.1), 0.9)
                var y = min(max(start.y + value.translation.height / previewSize.height, 0.06), 0.94)
                // 8 pt on screen, whatever the preview size.
                let thresholdX = 8 / previewSize.width
                let thresholdY = 8 / previewSize.height
                var next = Snap()
                if abs(x - 0.5) < thresholdX {
                    x = 0.5
                    next.vertical = true
                }
                // Targets: the frame centre, and the Top / Bottom positions with the caption's edge on the safe-zone line.
                let half = dragBlockHeight / 2
                let targets: [(center: Double, line: Double)] = [
                    (0.5, 0.5),
                    (Self.safeTop + half, Self.safeTop),
                    (Self.safeBottom - half, Self.safeBottom),
                ]
                if let target = targets.min(by: { abs($0.center - y) < abs($1.center - y) }), abs(target.center - y) < thresholdY {
                    y = target.center
                    next.horizontal = target.line
                }
                snap = next
                dragCenter = CaptionCenter(x: x, y: y)
            }
            .onEnded { _ in
                if let dragCenter {
                    if let dragTextID {
                        app.mutate { project in
                            if let index = project.texts?.firstIndex(where: { $0.id == dragTextID }) {
                                project.texts?[index].center = dragCenter
                            }
                        }
                    } else {
                        app.mutate { $0.style.center = dragCenter }
                    }
                }
                dragCenter = nil
                dragTextID = nil
                dragStart = nil
                snap = Snap()
            }
    }

    /// Edges of `CaptionLayout.safeRect`, as fractions of the frame height.
    private static let safeTop = 0.12
    private static let safeBottom = 0.80

    /// Height of the caption on screen now (or the first one) as a fraction of the frame.
    private func blockHeight(_ project: Project) -> Double {
        guard let rect = captionRect(project) else { return 0 }
        return rect.height / CaptionLayout.canvas.height
    }

    /// Where the caption block sits now, so a drag moves it from there instead of jumping.
    private func currentCenter(_ project: Project) -> CaptionCenter {
        if let center = project.style.center { return center }
        guard let rect = captionRect(project) else { return CaptionCenter(x: 0.5, y: 0.7) }
        return CaptionCenter(x: 0.5, y: rect.midY / CaptionLayout.canvas.height)
    }

    /// The caption on screen now, or the first one, on the design canvas.
    private func captionRect(_ project: Project) -> CGRect? {
        let layout = CaptionLayout(phrases: project.trimmedPhrases(shifted: false), style: project.style, language: project.language)
        let rect = (layout.state(at: clock?.currentMs ?? 0)?.phrase ?? layout.phrases.first)?.rect
        return rect.flatMap { $0.isNull ? nil : $0 }
    }

    private var tools: some View {
        HStack(spacing: 0) {
            tool("paintbrush", "Style", active: sheet == .style) { sheet = .style }
            tool("textformat", "Text", active: textDraft != nil) {
                clock?.pause()
                textDraft = TextLayer()
            }
            tool("scissors", "Trim", active: trimming) {
                clock?.pause()
                if !trimming, let project { selectedSegment = segmentIndex(project, at: clock?.currentMs ?? 0) }
                trimming.toggle()
            }
            tool("rectangle.dashed", "Safe zones", active: safe) { safe.toggle() }
        }
        .frame(maxWidth: .infinity)
    }

    private func tool(_ icon: String, _ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: Space.xxs) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 38, height: 38)
                    .foregroundStyle(active ? Ink.lime : Ink.text)
                    .background(Circle().fill(active ? Ink.lime.opacity(0.14) : Color.white.opacity(0.06)))
                    .overlay(Circle().strokeBorder(active ? Ink.lime.opacity(0.34) : Ink.line, lineWidth: 1))
                Text(title)
                    .font(.app(10.5, .medium))
                    .foregroundStyle(active ? Ink.lime : Ink.text.opacity(0.75))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private func timeline(_ project: Project) -> some View {
        let words = project.trimmedPhrases(shifted: false).flatMap(\.words)
        let ms = clock?.currentMs ?? 0
        let activeID = words.first { ms >= $0.startMs && ms <= $0.endMs }?.id
        // Pauses between words have no active word, so scrolling follows the last word that started.
        let anchorID = words.last { $0.startMs <= ms }?.id ?? words.first?.id
        return VStack(spacing: Space.s) {
            transport(project)
            scrubber(project)
            if !trimming, let texts = project.texts?.filter({ !$0.isEmpty }), !texts.isEmpty {
                textTracks(texts, project: project)
            }

            ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: Space.xxs) {
                    ForEach(words) { word in
                        let active = word.id == activeID
                        Button {
                            selectedWordID = word.id
                            clock?.pause()
                            clock?.seek(to: word.startMs)
                        } label: {
                            VStack(spacing: 1) {
                                Text(word.text)
                                    .font(.app(10.5, .medium))
                                    .lineLimit(1)
                                Text(String(format: "%.1f", Double(project.outputMs(word.startMs) / 100) / 10))
                                    .font(.mono(7.5))
                                    .opacity(0.65)
                            }
                            .foregroundStyle(
                                selectedWordID == word.id ? Ink.lime : (active ? Ink.text : Ink.muted)
                            )
                            .padding(.horizontal, Space.xs)
                            .frame(height: 34)
                            .background {
                                RoundedRectangle(cornerRadius: 7)
                                    .fill(active ? Ink.lime.opacity(0.16) : Color.white.opacity(0.07))
                            }
                            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(
                                selectedWordID == word.id ? Ink.lime.opacity(0.5) : Color.white.opacity(0.08),
                                lineWidth: 1
                            ))
                        }
                        .buttonStyle(.plain)
                        .simultaneousGesture(TapGesture(count: 2).onEnded {
                            selectedWordID = word.id
                            clock?.pause()
                            sheet = .text
                        })
                        .overlay(alignment: .top) {
                            if let hex = word.colorHex {
                                Circle().fill(Color(hexString: hex)).frame(width: 5, height: 5).offset(y: -2.5)
                            }
                        }
                        .anchorPreference(key: SelectedWordBounds.self, value: .bounds) { selectedWordID == word.id ? $0 : nil }
                        .id(word.id)
                    }
                }
                .padding(.vertical, 3)
            }
            .scrollIndicators(.hidden)
            .opacity(trimming ? 0 : 1)
            .allowsHitTesting(!trimming)
            .overlay {
                if trimming { pieceActions(project) }
            }
            .onChange(of: selectedWordID) { coloring = false }
            .onChange(of: anchorID) { _, id in
                guard let id, clock?.isPlaying == true || scrubbing else { return }
                withAnimation(.easeOut(duration: 0.2)) { reader.scrollTo(id, anchor: .center) }
            }
            // A tapped word stays selected only while the playhead rests on it; otherwise the chips would
            // show two highlighted words while the video shows one.
            .onChange(of: clock?.isPlaying == true || scrubbing) { _, moving in
                if moving { selectedWordID = nil }
            }
            }
        }
        .padding(Space.s)
        .glassCard(20)
        .overlayPreferenceValue(SelectedWordBounds.self) { anchor in
            GeometryReader { geo in
                if let anchor, let selectedWordID, !trimming, sheet == nil, let at = project.locate(selectedWordID) {
                    let word = geo[anchor]
                    let half = menuWidth / 2
                    let x = min(max(word.midX, half), geo.size.width - half)
                    // The menu's bottom sits just above the chip, so the chip stays tappable for a double tap.
                    wordMenu(project, wordID: selectedWordID, at: at)
                        .fixedSize()
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { menuWidth = $0 }
                        .frame(width: geo.size.width, height: max(0, word.minY - Space.xs), alignment: .bottom)
                        .offset(x: x - geo.size.width / 2)
                        .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .bottom)))
                }
            }
            .animation(.easeOut(duration: 0.15), value: selectedWordID)
        }
    }

    /// Quick actions for the tapped word, floating above the word chips.
    private func wordMenu(_ project: Project, wordID: UUID, at: (phrase: Int, word: Int)) -> some View {
        let colorHex = project.phrases[at.phrase].words[at.word].colorHex
        let previousID = at.phrase > 0 ? project.phrases[at.phrase - 1].id : nil
        let firstPhrase = previousID.map { id in !project.trimmedPhrases(shifted: false).contains { $0.id == id } } ?? true
        return VStack(spacing: Space.xs) {
            if coloring {
                wordColors(selected: colorHex, wordID: wordID)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            menuBar(wordID: wordID, at: at, colorHex: colorHex, firstPhrase: firstPhrase)
        }
        .animation(.easeOut(duration: 0.15), value: coloring)
    }

    private func menuBar(wordID: UUID, at: (phrase: Int, word: Int), colorHex: String?, firstPhrase: Bool) -> some View {
        HStack(spacing: 0) {
            menuItem("character.cursor.ibeam", "Edit") { sheet = .text }
            menuItem("timer", "Timing") { sheet = .timing }
            menuItem("paintpalette", "Color", active: colorHex != nil || coloring) {
                coloring.toggle()
            }
            if at.word == 0 {
                menuItem("arrow.uturn.left", "Join") {
                    app.mutate { $0.splitOrJoin(at: wordID) }
                }
                .disabled(firstPhrase)
                .opacity(firstPhrase ? 0.35 : 1)
            } else {
                menuItem("arrow.turn.down.left", "Split") {
                    app.mutate { $0.splitOrJoin(at: wordID) }
                }
            }
            menuItem("trash", "Delete", tint: Color(hex: 0xFF6B5A)) {
                selectedWordID = nil
                app.mutate { $0.deleteWord(wordID) }
            }
        }
        .padding(.horizontal, Space.xxs)
        .frame(height: 54)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: 0x1A1C25).opacity(0.97)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
    }

    /// Colour for the tapped word; the slashed circle returns it to the style's text colour.
    private func wordColors(selected: String?, wordID: UUID) -> some View {
        HStack(spacing: Space.xs) {
            swatch(nil, selected: selected == nil, wordID: wordID)
            ForEach(StyleSheet.palette, id: \.self) { hex in
                swatch(hex, selected: selected?.uppercased() == hex, wordID: wordID)
            }
        }
        .padding(.horizontal, Space.s)
        .frame(height: 46)
        .background(Capsule().fill(Color(hex: 0x1A1C25).opacity(0.97)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
    }

    private func swatch(_ hex: String?, selected: Bool, wordID: UUID) -> some View {
        Button {
            app.mutate { $0.setColor(hex, for: wordID) }
            coloring = false
        } label: {
            Group {
                if let hex {
                    Circle().fill(Color(hexString: hex))
                } else {
                    Image(systemName: "circle.slash")
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(Ink.text.opacity(0.7))
                }
            }
            .frame(width: 24, height: 24)
            .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: hex == nil ? 0 : 1))
            .padding(3)
            .overlay { if selected { Circle().strokeBorder(Ink.text, lineWidth: 2) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(hex ?? "Style color")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func menuItem(_ icon: String, _ title: String, active: Bool = false, tint: Color = Ink.text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                    .frame(height: 18)
                Text(title)
                    .font(.app(9.5, .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(active ? Ink.lime : tint)
            .frame(width: 58, height: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func transport(_ project: Project) -> some View {
        let playing = clock?.isPlaying ?? false
        let muted = clock?.isMuted ?? false
        return HStack(spacing: Space.s) {
            Button {
                clock?.toggle()
            } label: {
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color(hex: 0x0A0B10))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Ink.text))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(playing ? "Pause" : "Play")

            Text("\(TimeText.precise(project.outputMs(clock?.currentMs ?? 0))) / \(TimeText.precise(project.clipDurationMs))")
                .font(.mono(13))
                .foregroundStyle(Ink.text.opacity(0.85))
                .monospacedDigit()
                .lineLimit(1)
                .frame(maxWidth: .infinity)

            Button {
                clock?.isMuted.toggle()
            } label: {
                Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(muted ? Ink.dim : Ink.text)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.white.opacity(0.07)))
                    .overlay(Circle().strokeBorder(Ink.line, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(muted ? "Unmute" : "Mute")
        }
    }

    /// Waveform the user drags across to move the playhead; playback resumes on release if it was running.
    /// In trim mode each segment is framed, and the selected one's edges set where it starts and ends.
    private func scrubber(_ project: Project) -> some View {
        let total = Double(max(1, project.durationMs))
        let segments = displayedSegments(project)
        let progress = min(max(Double(clock?.currentMs ?? 0) / total, 0), 1)
        return GeometryReader { geo in
            let width = geo.size.width
            let x = { (ms: Int) in width * Double(ms) / total }
            ZStack(alignment: .leading) {
                WaveformView(samples: project.waveform, progress: progress)
                    .padding(.vertical, 6)
                ForEach(Self.gaps(between: segments, durationMs: project.durationMs), id: \.self) { gap in
                    Rectangle().fill(Color.black.opacity(0.6)).frame(width: max(0, x(gap.end) - x(gap.start))).offset(x: x(gap.start))
                }
                .allowsHitTesting(false)
                if trimming {
                    ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                        let selected = index == selectedSegment
                        RoundedRectangle(cornerRadius: 6)
                            .fill(selected ? Ink.lime.opacity(0.12) : Color.clear)
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(
                                selected ? Ink.lime : Color.white.opacity(0.55),
                                lineWidth: selected ? 2 : 1.5
                            ))
                            // Touching segments keep a visible seam.
                            .padding(.horizontal, 1)
                            .frame(width: max(0, x(segment.end) - x(segment.start)))
                            .offset(x: x(segment.start))
                    }
                    .allowsHitTesting(false)
                }
                Capsule()
                    .fill(trimming ? Ink.text : Ink.lime)
                    .frame(width: 3)
                    .overlay(alignment: .top) {
                        Circle().fill(trimming ? Ink.text : Ink.lime).frame(width: 11, height: 11).offset(y: -4)
                    }
                    .offset(x: width * progress - 1.5)
                    .allowsHitTesting(false)
                if trimming, segments.indices.contains(selectedSegment) {
                    let segment = segments[selectedSegment]
                    segmentHandle(project, index: selectedSegment, edge: .leading, width: width).offset(x: x(segment.start) - 15)
                    segmentHandle(project, index: selectedSegment, edge: .trailing, width: width).offset(x: x(segment.end) - 15)
                }
            }
            .coordinateSpace(.named("scrubber"))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard let clock, width > 0 else { return }
                        if !scrubbing {
                            scrubbing = true
                            resumeAfterScrub = clock.isPlaying
                            clock.pause()
                        }
                        let ms = scrubMs(value.location.x, width: width, project: project)
                        clock.seek(to: ms, exact: false)
                        if trimming { selectedSegment = segmentIndex(project, at: ms) }
                    }
                    .onEnded { value in
                        guard let clock, width > 0 else { return }
                        clock.seek(to: scrubMs(value.location.x, width: width, project: project))
                        if resumeAfterScrub { clock.toggle() }
                        scrubbing = false
                    }
            )
        }
        .frame(height: 40)
        .accessibilityElement(children: trimming ? .contain : .ignore)
        .accessibilityLabel("Playhead")
        .accessibilityValue(TimeText.precise(project.outputMs(clock?.currentMs ?? 0)))
        .accessibilityAdjustableAction { direction in
            guard let clock else { return }
            let step = direction == .increment ? 1000 : -1000
            clock.seek(to: snapToKept(clock.currentMs + step, project: project))
        }
    }

    /// One bar per text layer under the waveform, on the same source-time scale; tap opens the text, edges drag its timing.
    private func textTracks(_ texts: [TextLayer], project: Project) -> some View {
        let total = Double(max(1, project.durationMs))
        return GeometryReader { geo in
            let x = { (outputMs: Int) in Double(project.sourceMs(outputMs)) / total * geo.size.width }
            ForEach(Array(texts.enumerated()), id: \.element.id) { index, layer in
                let timing = trackDrag?.id == layer.id ? (trackDrag!.start, trackDrag!.end) : (layer.startMs, layer.endMs)
                let start = x(timing.0 ?? 0)
                let end = x(timing.1 ?? project.clipDurationMs)
                Button {
                    clock?.pause()
                    textDraft = layer
                } label: {
                    Text(layer.text.replacingOccurrences(of: "\n", with: " "))
                        .font(.app(11, .semibold))
                        .foregroundStyle(Color(hex: 0x0A0B10))
                        .lineLimit(1)
                        .padding(.horizontal, Self.trackHandleTab + 4)
                        .frame(width: max(end - start, 14), height: Self.textTrackHeight, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0xC9B8FF)))
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain)
                .overlay(alignment: .leading) {
                    // A bar too short for two handles keeps only the end one.
                    if end - start >= 28 {
                        trackHandle(layer, isStart: true, project: project, width: geo.size.width)
                            .offset(x: -Self.trackHandleHit / 2 + Self.trackHandleTab / 2)
                    }
                }
                .overlay(alignment: .trailing) {
                    trackHandle(layer, isStart: false, project: project, width: geo.size.width)
                        .offset(x: Self.trackHandleHit / 2 - Self.trackHandleTab / 2)
                }
                .offset(x: start, y: CGFloat(index) * (Self.textTrackHeight + 6))
                .accessibilityLabel("Text: \(layer.text)")
                .accessibilityValue("\(TimeText.precise(layer.startMs ?? 0)) to \(TimeText.precise(layer.endMs ?? project.clipDurationMs))")
            }
        }
        .coordinateSpace(name: Self.textTrackSpace)
        .frame(height: CGFloat(texts.count) * (Self.textTrackHeight + 6) - 6)
    }

    private func trackHandle(_ layer: TextLayer, isStart: Bool, project: Project, width: CGFloat) -> some View {
        UnevenRoundedRectangle(
            topLeadingRadius: isStart ? 5 : 0, bottomLeadingRadius: isStart ? 5 : 0,
            bottomTrailingRadius: isStart ? 0 : 5, topTrailingRadius: isStart ? 0 : 5
        )
            .fill(Color(hex: 0x7B5CFF))
            .overlay(Capsule().fill(Color.white.opacity(0.9)).frame(width: 2, height: 12))
            .frame(width: Self.trackHandleTab, height: Self.textTrackHeight)
            // The hit area reaches past the bar's edge so a finger finds it without covering the bar.
            .frame(width: Self.trackHandleHit, height: Self.textTrackHeight + 8)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .named(Self.textTrackSpace))
                    .onChanged { value in
                        clock?.pause()
                        let source = Int(Double(min(max(value.location.x, 0), width)) / Double(max(width, 1)) * Double(project.durationMs))
                        let clip = project.clipDurationMs
                        var draft = trackDrag?.id == layer.id ? trackDrag! : (layer.id, layer.startMs, layer.endMs)
                        let ms = project.outputMs(source)
                        if isStart {
                            let value = min(ms, (draft.end ?? clip) - Self.minimumTextMs)
                            draft.start = value <= 0 ? nil : value
                        } else {
                            let value = max(ms, (draft.start ?? 0) + Self.minimumTextMs)
                            draft.end = value >= clip ? nil : value
                        }
                        trackDrag = draft
                        clock?.seek(to: project.sourceMs(isStart ? draft.start ?? 0 : max((draft.end ?? clip) - 1, 0)))
                    }
                    .onEnded { _ in
                        guard let draft = trackDrag else { return }
                        app.mutate { project in
                            if let index = project.texts?.firstIndex(where: { $0.id == draft.id }) {
                                project.texts?[index].startMs = draft.start
                                project.texts?[index].endMs = draft.end
                            }
                        }
                        trackDrag = nil
                    }
            )
            .accessibilityHidden(true)
    }

    private static let textTrackSpace = "textTracks"
    private static let minimumTextMs = 300
    private static let textTrackHeight: CGFloat = 28
    private static let trackHandleTab: CGFloat = 12
    private static let trackHandleHit: CGFloat = 40

    private func scrubMs(_ x: CGFloat, width: CGFloat, project: Project) -> Int {
        snapToKept(Int(min(max(x / width, 0), 1) * Double(project.durationMs)), project: project)
    }

    /// Deleted and trimmed-off parts play nowhere, so the playhead snaps to the nearest kept instant.
    private func snapToKept(_ ms: Int, project: Project) -> Int {
        let ranges = project.keptRanges
        guard !ranges.contains(where: { $0.contains(ms) }) else { return ms }
        let nearest = ranges.min { a, b in
            min(abs(ms - a.start), abs(ms - a.end)) < min(abs(ms - b.start), abs(ms - b.end))
        }
        guard let nearest else { return ms }
        return ms < nearest.start ? nearest.start : max(nearest.start, nearest.end - 1)
    }

    private static let minimumSegmentMs = 300

    private func displayedSegments(_ project: Project) -> [ClipRange] {
        var segments = project.segments
        if let segmentDraft, segments.indices.contains(segmentDraft.index) { segments[segmentDraft.index] = segmentDraft.range }
        return segments
    }

    private static func gaps(between segments: [ClipRange], durationMs: Int) -> [ClipRange] {
        let edges = [0] + segments.flatMap { [$0.start, $0.end] } + [durationMs]
        return stride(from: 0, to: edges.count - 1, by: 2).compactMap { i in
            edges[i + 1] > edges[i] ? ClipRange(start: edges[i], end: edges[i + 1]) : nil
        }
    }

    /// The segment under the playhead; a time in a gap belongs to the segment before it.
    private func segmentIndex(_ project: Project, at ms: Int) -> Int {
        let segments = project.segments
        return segments.firstIndex { $0.contains(ms) } ?? segments.lastIndex { $0.start <= ms } ?? 0
    }

    /// Split cuts the segment under the playhead in two; Delete drops the selected segment.
    private func pieceActions(_ project: Project) -> some View {
        let ms = clock?.currentMs ?? 0
        let segments = project.segments
        let canSplit = segments.contains { ms - $0.start >= Self.minimumSegmentMs && $0.end - ms >= Self.minimumSegmentMs }
        return HStack(spacing: Space.xs) {
            pieceButton("square.split.2x1", "Split", enabled: canSplit) {
                app.mutate { $0.splitSegment(at: ms, minimum: Self.minimumSegmentMs) }
                if let project = self.project { selectedSegment = segmentIndex(project, at: ms) }
            }
            pieceButton("trash", "Delete", enabled: segments.count > 1) {
                let index = selectedSegment
                app.mutate { $0.removeSegment(at: index) }
                selectedSegment = max(0, min(index, (self.project?.segments.count ?? 1) - 1))
                applyTrim()
            }
        }
    }

    private func pieceButton(_ icon: String, _ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.app(12.5, .semibold))
                .foregroundStyle(Ink.text)
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.07)))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Ink.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }

    /// New bounds for a segment edge: it stays inside the source, off its neighbours and at least the minimum long.
    private func movedEdge(_ project: Project, index: Int, edge: HorizontalEdge, to ms: Int, from range: ClipRange) -> ClipRange {
        let segments = project.segments
        var range = range
        if edge == .leading {
            let floor = index > 0 ? segments[index - 1].end : 0
            range.start = min(max(ms, floor), range.end - Self.minimumSegmentMs)
        } else {
            let ceiling = index + 1 < segments.count ? segments[index + 1].start : project.durationMs
            range.end = max(min(ms, ceiling), range.start + Self.minimumSegmentMs)
        }
        return range
    }

    private func commitSegment(index: Int, range: ClipRange) {
        app.mutate { project in
            var segments = project.segments
            guard segments.indices.contains(index) else { return }
            segments[index] = range
            project.setSegments(segments)
        }
        applyTrim()
    }

    private func segmentHandle(_ project: Project, index: Int, edge: HorizontalEdge, width: CGFloat) -> some View {
        let current = project.segments.indices.contains(index) ? project.segments[index] : ClipRange(start: 0, end: project.durationMs)
        return Capsule()
            .fill(Ink.lime)
            .frame(width: 8, height: 40)
            .overlay(Capsule().fill(Color(hex: 0x0A0B10).opacity(0.6)).frame(width: 2, height: 14))
            .frame(width: 30, height: 40)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("scrubber"))
                    .onChanged { value in
                        guard width > 0, project.segments.indices.contains(index) else { return }
                        clock?.pause()
                        let ms = Int(min(max(value.location.x / width, 0), 1) * Double(project.durationMs))
                        let range = movedEdge(project, index: index, edge: edge, to: ms, from: segmentDraft?.range ?? current)
                        segmentDraft = (index, range)
                        clock?.seek(to: edge == .leading ? range.start : range.end, exact: false)
                    }
                    .onEnded { _ in
                        guard let draft = segmentDraft else { return }
                        segmentDraft = nil
                        commitSegment(index: draft.index, range: draft.range)
                        clock?.seek(to: edge == .leading ? draft.range.start : max(draft.range.start, draft.range.end - 1000))
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(edge == .leading ? "Segment start" : "Segment end")
            .accessibilityValue(TimeText.precise(edge == .leading ? current.start : current.end))
            .accessibilityAdjustableAction { direction in
                let step = direction == .increment ? 500 : -500
                let ms = (edge == .leading ? current.start : current.end) + step
                commitSegment(index: index, range: movedEdge(project, index: index, edge: edge, to: ms, from: current))
            }
    }

    private func applyTrim() {
        guard let project, let clock else { return }
        clock.setRanges(project.keptRanges, durationMs: project.durationMs)
        let ms = snapToKept(clock.currentMs, project: project)
        if ms != clock.currentMs { clock.seek(to: ms) }
    }

    private func presets(_ project: Project) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Space.xs) {
                ForEach(CaptionPreset.allCases) { preset in
                    let selected = project.style.preset == preset
                    Button {
                        app.mutate { $0.style.apply(preset) }
                    } label: {
                        VStack(spacing: Space.xxs) {
                            CaptionSwatch(style: preset.style)
                                .frame(width: 56, height: 72)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(
                                    selected ? Ink.lime : Color.white.opacity(0.10),
                                    lineWidth: selected ? 1.5 : 1
                                ))
                            Text(preset.title)
                                .font(.app(9, selected ? .medium : .regular))
                                .foregroundStyle(selected ? Ink.lime : Ink.dim)
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(preset.title)
                }
            }
            .padding(.horizontal, Space.margin)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Space.margin)
    }

    private func load() async {
        guard !loaded else { return }
        loaded = true
        if app.current?.id != projectID {
            if let project = try? await app.store.load(id: projectID) {
                app.current = project
            }
        }
        guard let project = app.current, project.id == projectID else {
            app.alert = AppState.AlertMessage(title: "Project unavailable", message: "This project couldn’t be opened.")
            app.pop()
            return
        }
        let url = await app.store.sourceURL(for: project)
        sourceURL = url
        clock = PlayerClock(url: url)
        applyTrim()
        if !guideSeen {
            guideSeen = true
            sheet = .guide
        }
    }
}

/// Bounds of the selected word chip, so its menu opens right above it.
private struct SelectedWordBounds: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}
