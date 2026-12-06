import SwiftUI
import PhotosUI

struct HomeView: View {
    @Environment(AppState.self) private var app
    @State private var showPicker = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var renaming: ProjectSummary?
    @State private var deleting: ProjectSummary?
    @State private var draftTitle = ""
    @AppStorage("subzilo.projectSort") private var sortRaw = ProjectSort.edited.rawValue
    @AppStorage("subzilo.projectLayout") private var layoutRaw = ProjectLayout.grid.rawValue

    private var engineReady: Bool { app.models.phase == .ready }

    private var modelLoading: Bool {
        if case .loading = app.models.warmup { return true }
        return false
    }

    var body: some View {
        ZStack {
            ScreenBackground()
            VStack(spacing: 0) {
                header
                ScrollView {
                    VStack(spacing: 0) {
                        hero
                        if !engineReady {
                            engineBanner.padding(.top, Space.s)
                        } else if app.models.warmup != .ready {
                            warmupBanner.padding(.top, Space.s)
                        }
                        recentHeader
                        recent
                    }
                }
                .scrollIndicators(.hidden)
            }
            .padding(.horizontal, Space.margin)
            .padding(.bottom, Space.m)
        }
        .toolbar(.hidden, for: .navigationBar)
        .photosPicker(isPresented: $showPicker, selection: $pickerItem, matching: .videos, preferredItemEncoding: .current)
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                await app.importPickerItem(item)
                pickerItem = nil
            }
        }
        .alert("Rename project", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $draftTitle)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                if let id = renaming?.id {
                    Task { await app.renameProject(id: id, to: draftTitle) }
                }
            }
        }
        .confirmationDialog(
            "Delete \u{201C}\(deleting?.title ?? "")\u{201D}?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible,
            presenting: deleting
        ) { summary in
            Button("Delete", role: .destructive) {
                Task { await app.deleteProject(id: summary.id) }
            }
        } message: { _ in
            Text("Captions and edits are removed. The original video in Photos stays.")
        }
        .task { await app.reload() }
    }

    private var header: some View {
        HStack {
            Wordmark()
            Spacer()
            IconCircle(systemName: "slider.horizontal.3", label: "Settings") {
                app.push(.settings)
            }
        }
        .frame(height: 44)
    }

    private var hero: some View {
        Button {
            showPicker = true
        } label: {
            HStack(spacing: Space.m) {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x0A0B10))
                    .frame(width: 60, height: 60)
                    .background(Circle().fill(Ink.lime))
                    .shadow(color: Ink.lime.opacity(0.45), radius: 18)
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text("New captions")
                        .font(.app(21, .semibold))
                        .tracking(-0.6)
                        .foregroundStyle(Ink.text)
                    MonoLabel(text: "MP4 · MOV · up to 3 min")
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Ink.dim)
            }
            .padding(.horizontal, Space.m)
            .frame(maxWidth: .infinity, minHeight: 112)
            .background {
                Ellipse()
                    .fill(Ink.lime.opacity(0.12))
                    .frame(width: 220, height: 140)
                    .blur(radius: 40)
                    .offset(x: -90)
            }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .glassCard(28)
            .contentShape(RoundedRectangle(cornerRadius: 28))
        }
        .buttonStyle(.plain)
        .disabled(modelLoading)
        .opacity(modelLoading ? 0.45 : 1)
        .accessibilityLabel("Choose a clip")
        .padding(.top, Space.s)
    }

    private var warmupBanner: some View {
        HStack(spacing: Space.s) {
            if app.models.warmup == .failed {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 15))
                    .foregroundStyle(Ink.lime)
            } else {
                ProgressView()
                    .tint(Ink.lime)
                    .controlSize(.small)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(app.models.warmup == .failed ? "Speech model didn’t load" : "Preparing the speech model")
                    .font(.app(12.5, .semibold))
                    .foregroundStyle(Ink.text)
                if app.models.warmup == .loading(firstBuild: true) {
                    Text("First launch after an update takes a few minutes. Keep Subzilo open.")
                        .font(.app(10.5))
                        .foregroundStyle(Ink.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if app.models.warmup == .failed {
                Button("Retry") { app.models.warmUp() }
                    .font(.app(12.5, .semibold))
                    .foregroundStyle(Ink.lime)
            }
        }
        .padding(Space.s)
        .background(RoundedRectangle(cornerRadius: 16).fill(Ink.lime.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Ink.lime.opacity(0.16), lineWidth: 1))
        .animation(.easeOut(duration: 0.2), value: app.models.warmup)
    }

    private var engineBanner: some View {
        Button {
            app.push(.modelSetup)
        } label: {
            HStack(spacing: Space.s) {
                Image(systemName: "arrow.down.circle")
                    .font(.system(size: 16))
                    .foregroundStyle(Ink.lime)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Speech model needed")
                        .font(.app(12.5, .semibold))
                        .foregroundStyle(Ink.text)
                    Text("Download \(app.models.sizeText)")
                        .font(.app(10.5))
                        .foregroundStyle(Ink.dim)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Ink.dim)
            }
            .padding(Space.s)
            .background(RoundedRectangle(cornerRadius: 16).fill(Ink.lime.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Ink.lime.opacity(0.16), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var recentHeader: some View {
        HStack(spacing: Space.xs) {
            Text("Projects")
                .font(.app(14, .semibold))
                .foregroundStyle(Ink.text)
            if !app.projects.isEmpty {
                MonoLabel(text: "\(app.projects.count)")
            }
            Spacer()
            if app.projects.count > 1 {
                Menu {
                    Picker("Sort by", selection: $sortRaw) {
                        ForEach(ProjectSort.allCases) { sort in
                            Text(sort.title).tag(sort.rawValue)
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Ink.text)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.white.opacity(0.07)))
                        .overlay(Circle().strokeBorder(Ink.line, lineWidth: 1))
                }
                .accessibilityLabel("Sort projects")
            }
            if !app.projects.isEmpty {
                IconCircle(
                    systemName: layoutRaw == ProjectLayout.grid.rawValue ? "list.bullet" : "square.grid.2x2",
                    size: 34,
                    label: layoutRaw == ProjectLayout.grid.rawValue ? "Show as list" : "Show as grid"
                ) {
                    layoutRaw = layoutRaw == ProjectLayout.grid.rawValue ? ProjectLayout.list.rawValue : ProjectLayout.grid.rawValue
                }
            }
        }
        .padding(.top, Space.l)
        .padding(.bottom, Space.s)
        .padding(.leading, 2)
    }

    private var sortedProjects: [ProjectSummary] {
        (ProjectSort(rawValue: sortRaw) ?? .edited).sorted(app.projects)
    }

    private var recent: some View {
        Group {
            if app.projects.isEmpty {
                VStack(spacing: Space.s) {
                    Text("No clips yet")
                        .font(.app(13, .medium))
                        .foregroundStyle(Ink.muted)
                    Button("Try a 15-second demo") {
                        Task { await app.importDemo() }
                    }
                    .font(.app(13, .semibold))
                    .foregroundStyle(Ink.lime)
                    .disabled(modelLoading)
                    .opacity(modelLoading ? 0.45 : 1)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, Space.xl)
                .glassCard(20)
            } else {
                ProjectCollection(
                    projects: sortedProjects,
                    layout: ProjectLayout(rawValue: layoutRaw) ?? .grid,
                    open: { summary in Task { await app.openProject(id: summary.id) } },
                    rename: { summary in
                        draftTitle = summary.title
                        renaming = summary
                    },
                    delete: { summary in deleting = summary }
                )
                .animation(.easeOut(duration: 0.2), value: layoutRaw)
                .animation(.easeOut(duration: 0.2), value: sortRaw)
            }
        }
    }
}

enum ProjectSort: String, CaseIterable, Identifiable {
    case edited, added, name, length

    var id: String { rawValue }

    var title: String {
        switch self {
        case .edited: "Last edited"
        case .added: "Date added"
        case .name: "Name"
        case .length: "Length"
        }
    }

    func sorted(_ projects: [ProjectSummary]) -> [ProjectSummary] {
        switch self {
        case .edited: projects.sorted { $0.updatedAt > $1.updatedAt }
        case .added: projects.sorted { $0.createdAt > $1.createdAt }
        case .name: projects.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .length: projects.sorted { $0.durationMs > $1.durationMs }
        }
    }
}

enum ProjectLayout: String {
    case grid, list
}

struct ProjectCollection: View {
    let projects: [ProjectSummary]
    let layout: ProjectLayout
    var open: (ProjectSummary) -> Void
    var rename: (ProjectSummary) -> Void
    var delete: (ProjectSummary) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Space.xs), count: 3)

    var body: some View {
        switch layout {
        case .grid:
            LazyVGrid(columns: columns, spacing: Space.xs) {
                ForEach(projects) { summary in
                    Button { open(summary) } label: {
                        ProjectCard(summary: summary)
                    }
                    .buttonStyle(.plain)
                    .contextMenu { actions(summary) }
                }
            }
        case .list:
            LazyVStack(spacing: Space.xs) {
                ForEach(projects) { summary in
                    Button { open(summary) } label: {
                        ProjectRow(summary: summary) {
                            Menu { actions(summary) } label: {
                                Image(systemName: "ellipsis")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Ink.muted)
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityLabel("Project actions")
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu { actions(summary) }
                }
            }
        }
    }

    @ViewBuilder
    private func actions(_ summary: ProjectSummary) -> some View {
        Button { rename(summary) } label: {
            Label("Rename", systemImage: "pencil")
        }
        Button(role: .destructive) { delete(summary) } label: {
            Label("Delete", systemImage: "trash")
        }
    }
}

struct ProjectRow<Trailing: View>: View {
    let summary: ProjectSummary
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: Space.s) {
            ProjectThumb(url: summary.thumbnailURL)
                .frame(width: 40, height: 71)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(summary.title)
                    .font(.app(14, .semibold))
                    .foregroundStyle(Ink.text)
                    .lineLimit(1)
                Text("\(TimeText.short(summary.durationMs)) · \(summary.updatedAt.formatted(.dateTime.day().month(.abbreviated)))")
                    .font(.mono(10))
                    .foregroundStyle(Ink.dim)
            }
            Spacer(minLength: Space.xs)
            if summary.status != .ready {
                PillBadge(text: "Draft", tint: Ink.text, filled: false)
            }
            trailing
        }
        .padding(.leading, Space.xs)
        .padding(.vertical, Space.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(18)
        .contentShape(RoundedRectangle(cornerRadius: 18))
    }
}

struct ProjectCard: View {
    let summary: ProjectSummary

    var body: some View {
        ProjectThumb(url: summary.thumbnailURL)
            .aspectRatio(9 / 16, contentMode: .fit)
            .overlay(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(summary.title)
                        .font(.app(11.5, .semibold))
                        .foregroundStyle(Ink.text)
                        .lineLimit(1)
                    Text(TimeText.short(summary.durationMs))
                        .font(.mono(9))
                        .foregroundStyle(Ink.text.opacity(0.7))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Space.xs)
                .padding(.top, Space.l)
                .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom))
            }
            .overlay(alignment: .topLeading) {
                if summary.status != .ready {
                    PillBadge(text: "Draft", tint: Ink.text, filled: false)
                        .background(Capsule().fill(Color.black.opacity(0.45)))
                        .padding(6)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
            .accessibilityElement(children: .combine)
    }
}
