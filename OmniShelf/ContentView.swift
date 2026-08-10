import SwiftUI
import UniformTypeIdentifiers

private enum AppSection: String, CaseIterable, Identifiable {
    case home
    case library
    case search
    case settings

    var id: Self { self }

    var title: String {
        switch self {
        case .home: "首页"
        case .library: "资料库"
        case .search: "搜索"
        case .settings: "设置"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .library: "square.grid.2x2"
        case .search: "magnifyingglass"
        case .settings: "gearshape"
        }
    }
}

private enum LibraryCategory: String, CaseIterable, Identifiable {
    case all
    case video
    case audio
    case image
    case document
    case folder
    case other

    var id: Self { self }

    var title: String {
        switch self {
        case .all: "全部"
        case .video: "视频"
        case .audio: "音频"
        case .image: "图片"
        case .document: "文档"
        case .folder: "文件夹"
        case .other: "其他"
        }
    }

    var systemImage: String {
        switch self {
        case .all: "rectangle.stack"
        case .video: "film"
        case .audio: "waveform"
        case .image: "photo"
        case .document: "doc.text"
        case .folder: "folder"
        case .other: "doc"
        }
    }
}

private struct LibraryItem: Identifiable, Hashable {
    let id = UUID()
    let sourceIdentifier: String
    let name: String
    let category: LibraryCategory
    let importedAt: Date
    var lastOpenedAt: Date?
    var isFavorite = false

    var icon: String { category.systemImage }
}

private struct ImportSummary: Identifiable {
    let id = UUID()
    let added: Int
    let skipped: Int
}

@MainActor
private final class AppModel: ObservableObject {
    @Published var selectedSection: AppSection = .home
    @Published var selectedCategory: LibraryCategory = .all
    @Published var selectedItem: LibraryItem?
    @Published var items: [LibraryItem] = []
    @Published var playingItem: LibraryItem?
    @Published var isPlaying = false
    @Published var searchText = ""
    @Published var networkMetadataEnabled = false
    @Published var importSummary: ImportSummary?

    var recentItems: [LibraryItem] {
        items
            .filter { $0.lastOpenedAt != nil }
            .sorted { ($0.lastOpenedAt ?? .distantPast) > ($1.lastOpenedAt ?? .distantPast) }
    }

    var visibleItems: [LibraryItem] {
        guard selectedCategory != .all else { return items }
        return items.filter { $0.category == selectedCategory }
    }

    var searchResults: [LibraryItem] {
        guard !searchText.isEmpty else { return items }
        return items.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    func importURLs(_ urls: [URL]) {
        var added = 0
        var skipped = 0

        for url in urls {
            let sourceIdentifier = url.standardizedFileURL.absoluteString
            if items.contains(where: { $0.sourceIdentifier == sourceIdentifier }) {
                skipped += 1
                continue
            }

            let category = Self.category(for: url)
            let displayName = uniqueDisplayName(for: url.lastPathComponent)
            items.append(
                LibraryItem(
                    sourceIdentifier: sourceIdentifier,
                    name: displayName.isEmpty ? "未命名项目" : displayName,
                    category: category,
                    importedAt: .now
                )
            )
            added += 1
        }

        importSummary = ImportSummary(added: added, skipped: skipped)
        selectedSection = .library
    }

    func open(_ item: LibraryItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].lastOpenedAt = .now
        selectedItem = items[index]

        if item.category == .audio || item.category == .video {
            playingItem = items[index]
            isPlaying = true
        }
    }

    func toggleFavorite(_ item: LibraryItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].isFavorite.toggle()
        selectedItem = items[index]
    }

    func remove(_ item: LibraryItem) {
        items.removeAll { $0.id == item.id }
        if playingItem?.id == item.id {
            playingItem = nil
            isPlaying = false
        }
        selectedItem = nil
    }

    private func uniqueDisplayName(for originalName: String) -> String {
        guard items.contains(where: { $0.name == originalName }) else { return originalName }

        let url = URL(fileURLWithPath: originalName)
        let base = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension
        var suffix = 2

        while true {
            let candidate = ext.isEmpty ? "\(base) (\(suffix))" : "\(base) (\(suffix)).\(ext)"
            if !items.contains(where: { $0.name == candidate }) { return candidate }
            suffix += 1
        }
    }

    private static func category(for url: URL) -> LibraryCategory {
        if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            return .folder
        }

        guard let type = UTType(filenameExtension: url.pathExtension) else { return .other }
        if type.conforms(to: .movie) { return .video }
        if type.conforms(to: .audio) { return .audio }
        if type.conforms(to: .image) { return .image }
        if type.conforms(to: .text) || type.conforms(to: .pdf) || type.conforms(to: .content) {
            return .document
        }
        return .other
    }
}

struct ContentView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @StateObject private var model = AppModel()
    @State private var showsPicker = false

    var body: some View {
        Group {
            if horizontalSizeClass == .compact {
                CompactShell(model: model, showsPicker: $showsPicker)
            } else {
                RegularShell(model: model, showsPicker: $showsPicker)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showsPicker) {
            UnifiedDocumentPicker { urls in
                model.importURLs(urls)
            }
            .ignoresSafeArea()
        }
        .sheet(item: $model.importSummary) { summary in
            ImportResultView(summary: summary)
                .presentationDetents([.medium])
        }
    }
}

private struct CompactShell: View {
    @ObservedObject var model: AppModel
    @Binding var showsPicker: Bool

    var body: some View {
        TabView(selection: $model.selectedSection) {
            NavigationStack {
                HomeView(model: model, showsPicker: $showsPicker)
            }
            .tabItem { Label("首页", systemImage: AppSection.home.systemImage) }
            .tag(AppSection.home)

            NavigationStack {
                LibraryView(model: model, showsPicker: $showsPicker)
            }
            .tabItem { Label("资料库", systemImage: AppSection.library.systemImage) }
            .tag(AppSection.library)

            NavigationStack {
                SearchView(model: model)
            }
            .tabItem { Label("搜索", systemImage: AppSection.search.systemImage) }
            .tag(AppSection.search)

            NavigationStack {
                SettingsView(model: model)
            }
            .tabItem { Label("设置", systemImage: AppSection.settings.systemImage) }
            .tag(AppSection.settings)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let playingItem = model.playingItem {
                MiniPlayer(model: model, item: playingItem)
            }
        }
    }
}

private struct RegularShell: View {
    @ObservedObject var model: AppModel
    @Binding var showsPicker: Bool

    var body: some View {
        NavigationSplitView {
            List {
                Section {
                    ForEach(AppSection.allCases) { section in
                        Button {
                            model.selectedSection = section
                        } label: {
                            Label(section.title, systemImage: section.systemImage)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(
                            model.selectedSection == section
                                ? Color.accentColor.opacity(0.18)
                                : Color.clear
                        )
                    }
                }

                Section("分类") {
                    ForEach(LibraryCategory.allCases) { category in
                        Button {
                            model.selectedCategory = category
                            model.selectedSection = .library
                        } label: {
                            Label(category.title, systemImage: category.systemImage)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("OmniShelf")
            .scrollContentBackground(.hidden)
            .glassBackground()
        } content: {
            NavigationStack {
                sectionView
            }
        } detail: {
            if let item = model.selectedItem {
                FileDetailView(model: model, item: item)
            } else {
                ContentUnavailableView("选择一个项目", systemImage: "sidebar.right")
                    .blackBackground()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let playingItem = model.playingItem {
                MiniPlayer(model: model, item: playingItem)
            }
        }
    }

    @ViewBuilder
    private var sectionView: some View {
        switch model.selectedSection {
        case .home:
            HomeView(model: model, showsPicker: $showsPicker)
        case .library:
            LibraryView(model: model, showsPicker: $showsPicker)
        case .search:
            SearchView(model: model)
        case .settings:
            SettingsView(model: model)
        }
    }
}

private struct HomeView: View {
    @ObservedObject var model: AppModel
    @Binding var showsPicker: Bool

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 240), spacing: 16)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if model.items.isEmpty {
                    EmptyLibraryView(showsPicker: $showsPicker)
                        .frame(maxWidth: .infinity, minHeight: 500)
                } else {
                    if let playing = model.playingItem {
                        sectionTitle("继续播放")
                        ContinueCard(item: playing) {
                            model.isPlaying = true
                        }
                    }

                    sectionTitle("最近访问")
                    if model.recentItems.isEmpty {
                        Text("打开或播放内容后，会显示在这里。")
                            .foregroundStyle(.secondary)
                    } else {
                        itemGrid(model.recentItems)
                    }

                    sectionTitle("最近导入")
                    itemGrid(Array(model.items.suffix(8).reversed()))

                    sectionTitle("快速分类")
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(LibraryCategory.allCases.filter { $0 != .all }) { category in
                            Button {
                                model.selectedCategory = category
                                model.selectedSection = .library
                            } label: {
                                Label(category.title, systemImage: category.systemImage)
                                    .frame(maxWidth: .infinity, minHeight: 64)
                            }
                            .buttonStyle(GlassButtonStyle())
                        }
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 1100, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("首页")
        .toolbar { AddToolbarButton(showsPicker: $showsPicker) }
        .glassBackground()
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(.title2.bold())
    }

    private func itemGrid(_ items: [LibraryItem]) -> some View {
        LazyVGrid(columns: columns, spacing: 16) {
            ForEach(items) { item in
                ItemCard(item: item) { model.open(item) }
            }
        }
    }
}

private struct EmptyLibraryView: View {
    @Binding var showsPicker: Bool

    var body: some View {
        ContentUnavailableView {
            Label("你的资料库是空的", systemImage: "books.vertical")
        } description: {
            Text("选择文件或文件夹。OmniShelf 默认引用原位置，不会修改源文件。")
        } actions: {
            Button("添加", systemImage: "plus") { showsPicker = true }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
    }
}

private struct LibraryView: View {
    @ObservedObject var model: AppModel
    @Binding var showsPicker: Bool

    private let columns = [GridItem(.adaptive(minimum: 145, maximum: 220), spacing: 16)]

    var body: some View {
        Group {
            if model.visibleItems.isEmpty {
                ContentUnavailableView(
                    "没有\(model.selectedCategory.title)内容",
                    systemImage: model.selectedCategory.systemImage,
                    description: Text("点击添加，从系统文件选择器选择文件或文件夹。")
                )
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(model.visibleItems) { item in
                            ItemCard(item: item) { model.open(item) }
                                .contextMenu {
                                    Button(item.isFavorite ? "取消收藏" : "收藏", systemImage: "star") {
                                        model.toggleFavorite(item)
                                    }
                                    Button("查看详情", systemImage: "info.circle") {
                                        model.selectedItem = item
                                    }
                                }
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: 1100)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle(model.selectedCategory.title)
        .toolbar { AddToolbarButton(showsPicker: $showsPicker) }
        .glassBackground()
    }
}

private struct SearchView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        List(model.searchResults) { item in
            Button { model.open(item) } label: {
                ItemRow(item: item)
            }
            .buttonStyle(.plain)
        }
        .overlay {
            if model.searchResults.isEmpty {
                ContentUnavailableView.search(text: model.searchText)
            }
        }
        .navigationTitle("搜索")
        .searchable(text: $model.searchText, prompt: "名称、标题或类型")
        .scrollContentBackground(.hidden)
        .glassBackground()
    }
}

private struct SettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section("网络元数据") {
                Toggle("允许网络匹配", isOn: $model.networkMetadataEnabled)
                Text("默认关闭。开启后仅发送匹配所需信息，不发送文件或完整路径。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("清除网络元数据缓存") {}
            }

            Section("缓存与存储") {
                LabeledContent("缩略图缓存", value: "0 MB")
                Button("清除缓存") {}
            }

            Section("支持与隐私") {
                Label("支持的格式", systemImage: "doc.badge.gearshape")
                Label("隐私与文件访问", systemImage: "hand.raised")
                LabeledContent("版本", value: "1.0")
            }
        }
        .navigationTitle("设置")
        .scrollContentBackground(.hidden)
        .blackBackground()
    }
}

private struct FileDetailView: View {
    @ObservedObject var model: AppModel
    let item: LibraryItem
    @State private var confirmsRemoval = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(.white.opacity(0.08))
                    .overlay {
                        Image(systemName: item.icon)
                            .font(.system(size: 72, weight: .light))
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: 340)

                VStack(spacing: 8) {
                    Text(item.name).font(.title.bold()).multilineTextAlignment(.center)
                    Text(item.category.title).foregroundStyle(.secondary)
                }

                Button(item.category == .audio || item.category == .video ? "播放" : "打开") {
                    model.open(item)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button(item.isFavorite ? "取消收藏" : "收藏", systemImage: "star") {
                    model.toggleFavorite(item)
                }
                .buttonStyle(.bordered)

                Divider()

                VStack(alignment: .leading, spacing: 14) {
                    LabeledContent("类型", value: item.category.title)
                    LabeledContent("导入时间", value: item.importedAt.formatted())
                    LabeledContent("存储方式", value: "引用原位置")
                }
                .frame(maxWidth: 520)

                Button("从资料库移除", role: .destructive) {
                    confirmsRemoval = true
                }
                .padding(.top, 20)
            }
            .padding(28)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("文件详情")
        .blackBackground()
        .alert("从资料库移除？", isPresented: $confirmsRemoval) {
            Button("取消", role: .cancel) {}
            Button("从资料库移除", role: .destructive) { model.remove(item) }
        } message: {
            Text("只会移除 OmniShelf 中的引用和记录，外部源文件不会被删除。")
        }
    }
}

private struct ItemCard: View {
    let item: LibraryItem
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(.white.opacity(0.08))
                    .overlay {
                        Image(systemName: item.icon)
                            .font(.system(size: 38, weight: .light))
                            .foregroundStyle(.white.opacity(0.82))
                    }
                    .aspectRatio(1.25, contentMode: .fit)

                Text(item.name)
                    .font(.headline)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                Text(item.category.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
        .buttonStyle(GlassButtonStyle())
        .accessibilityLabel("\(item.name)，\(item.category.title)")
    }
}

private struct ItemRow: View {
    let item: LibraryItem

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: item.icon)
                .frame(width: 44, height: 44)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading) {
                Text(item.name).lineLimit(1)
                Text(item.category.title).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if item.isFavorite { Image(systemName: "star.fill").foregroundStyle(.yellow) }
        }
        .contentShape(Rectangle())
    }
}

private struct ContinueCard: View {
    let item: LibraryItem
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: item.icon)
                    .font(.title2)
                    .frame(width: 56, height: 56)
                    .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading) {
                    Text(item.name).font(.headline).lineLimit(1)
                    Text("继续播放").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "play.fill")
            }
            .padding(14)
        }
        .buttonStyle(GlassButtonStyle())
    }
}

private struct MiniPlayer: View {
    @ObservedObject var model: AppModel
    let item: LibraryItem

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.icon)
                .frame(width: 40, height: 40)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            Text(item.name).font(.subheadline.weight(.semibold)).lineLimit(1)
            Spacer()
            Button {
                model.isPlaying.toggle()
            } label: {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(model.isPlaying ? "暂停" : "播放")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Divider() }
    }
}

private struct ImportResultView: View {
    let summary: ImportSummary
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 22) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 54))
                .foregroundStyle(.green)
            Text("添加完成").font(.title2.bold())
            HStack(spacing: 28) {
                LabeledContent("已添加", value: "\(summary.added)")
                LabeledContent("已跳过", value: "\(summary.skipped)")
            }
            Button("查看资料库") { dismiss() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .blackBackground()
    }
}

private struct AddToolbarButton: ToolbarContent {
    @Binding var showsPicker: Bool

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button("添加", systemImage: "plus") { showsPicker = true }
                .accessibilityHint("打开系统选择器，选择文件或文件夹")
        }
    }
}

private struct GlassButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(.white.opacity(0.12), lineWidth: 1)
            }
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

private extension View {
    func glassBackground() -> some View {
        modifier(GlassBackgroundModifier())
    }

    func blackBackground() -> some View {
        background(Color.black.ignoresSafeArea())
    }
}

private struct GlassBackgroundModifier: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content.background {
            if reduceTransparency {
                Color(red: 0.055, green: 0.065, blue: 0.08).ignoresSafeArea()
            } else {
                ZStack {
                    LinearGradient(
                        colors: [
                            Color(red: 0.04, green: 0.13, blue: 0.17),
                            Color(red: 0.12, green: 0.07, blue: 0.18),
                            Color.black
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .ignoresSafeArea()
                    Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
                }
            }
        }
    }
}

#Preview("iPhone") {
    ContentView()
}
