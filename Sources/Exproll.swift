import SwiftUI
import AppKit

@main struct Exproll: App {
    @AppStorage("showAngler") private var showAngler = true

    var body: some Scene {
        Window("Exproll", id: "browser") {
            TabbedBrowser(showAngler: $showAngler)
                .frame(minWidth: 760, minHeight: 520)
                .onAppear {
                    // Load the bundled image directly, bypassing stale system icon caches.
                    if let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleIconFile") as? String,
                       let url = Bundle.main.url(forResource: name, withExtension: "icns"),
                       let icon = NSImage(contentsOf: url) {
                        NSApp.applicationIconImage = icon
                    }
                }
        }.defaultSize(width: 1020, height: 660)
        .commands {
            CommandGroup(after: .toolbar) {
                Toggle("チョウチンアンコウを表示", isOn: $showAngler)
            }
        }
    }
}

private let home = FileManager.default.homeDirectoryForCurrentUser
private let commonPlaces = [
    ("Home", "house", home),
    ("Desktop", "desktopcomputer", home.appendingPathComponent("Desktop")),
    ("Downloads", "arrow.down.circle", home.appendingPathComponent("Downloads")),
    ("Documents", "doc.text", home.appendingPathComponent("Documents")),
    ("Pictures", "photo", home.appendingPathComponent("Pictures"))
]
private let macPlaces = [
    ("Applications", "square.grid.2x2", URL(fileURLWithPath: "/Applications")),
    ("Volumes", "externaldrive", URL(fileURLWithPath: "/Volumes")),
    ("Root", "internaldrive", URL(fileURLWithPath: "/")),
    ("Trash", "trash", FileOperations.trash)
]

enum Move { case visit, back, forward, refresh }

@MainActor final class Explorer: ObservableObject, Identifiable {
    let id = UUID()
    @Published var favorites = Favorites()
    @Published var current = home
    @Published var path = home.path
    @Published var rows = [Entry]()
    @Published var order = EntryOrder()

    func sort(by column: EntryOrder.Column) {
        order.select(column)
        rows.sort(by: order.precedes)
    }

    @Published var back = [URL]()
    @Published var forward = [URL]()
    @Published var hidden = false
    @Published var hiddenFolders = false
    @Published var selected: URL?
    private var monitor: Any?

    @Published var working: String?
    private static var sharedCut: (url: URL, id: FileOperations.Identity, change: Int)?
    private var cutItem: (url: URL, id: FileOperations.Identity, change: Int)? {
        get { Self.sharedCut }
        set {
            objectWillChange.send()
            Self.sharedCut = newValue
        }
    }
    private let clipboard = NSPasteboard.general

    func isCut(_ url: URL) -> Bool {
        cutItem?.url == url && cutItem?.change == clipboard.changeCount
    }

    func copy(_ entry: Entry, cut: Bool) {
        do {
            let identity = try FileOperations.Identity(entry.url)
            clipboard.clearContents()
            cutItem = nil
            guard clipboard.writeObjects([entry.url as NSURL]) else {
                error = "クリップボードに書き込めませんでした。"
                return
            }
            if cut { cutItem = (entry.url, identity, clipboard.changeCount) }
        } catch { self.error = error.localizedDescription }
    }

    func paste(into folder: URL) {
        guard working == nil else { return }
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        guard let files = clipboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL],
              !files.isEmpty else {
            error = "貼り付けるファイルまたはフォルダをコピーしてください。"
            return
        }
        // Only a cut initiated here can move files. Other apps always supply copies.
        let cut = files.count == 1 && cutItem?.change == clipboard.changeCount &&
            cutItem?.url.path == files[0].path ? cutItem : nil
        working = cut == nil ? "コピー中…" : "移動中…"
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result {
                    try files.map { try FileOperations.paste($0, into: folder, cut: cut?.id) }
                }
            }.value
            working = nil
            switch result {
            case .success(let outputs):
                if let cut {
                    favorites.moved(cut.url, to: outputs[0])
                    if clipboard.changeCount == cut.change { clipboard.clearContents() }
                    cutItem = nil
                }
                if current.path == folder.path { search = "" }
            case .failure(let failure):
                error = failure.localizedDescription
            }
            go(current, .refresh)
        }
    }

    func discard(_ entry: Entry) {
        guard working == nil else { return }
        working = "ゴミ箱に移動中…"
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try FileOperations.discard(entry.url) }
            }.value
            working = nil
            switch result {
            case .success:
                if isCut(entry.url) { clipboard.clearContents(); cutItem = nil }
                if entry.folder { favorites.discarded(entry.url) }
            case .failure(let failure):
                error = failure.localizedDescription
            }
            go(current, .refresh)
        }
    }

    func suspend() {
        request?.cancel()
        stopKeys()
    }

    func stopKeys() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    var filtered: [Entry] {
        search.isEmpty ? rows : rows.filter { $0.name.localizedStandardContains(search) }
    }

    func startKeys(scroll: ScrollViewProxy) {
        stopKeys()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let window = event.window, window.isKeyWindow,
                  window.sheetParent == nil, window.attachedSheet == nil,
                  !(window.firstResponder is NSTextView), !self.busy, self.working == nil else { return event }
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if modifiers == .command {
                switch event.charactersIgnoringModifiers {
                case "v":
                    if !event.isARepeat { self.paste(into: self.current) }
                case "c", "x":
                    guard let item = self.filtered.first(where: { $0.url == self.selected }) else { return event }
                    self.copy(item, cut: event.charactersIgnoringModifiers == "x")
                default: return event
                }
                return nil
            }
            guard modifiers.isEmpty, [120, 125, 126].contains(event.keyCode) else { return event }
            let entries = self.filtered
            guard !entries.isEmpty else { return event }
            let index = entries.firstIndex { $0.url == self.selected }
            if event.keyCode == 120 {
                guard let index else { return event }
                self.rename(entries[index])
            } else {
                let next = event.keyCode == 125 ? min((index ?? -1) + 1, entries.count - 1) : max((index ?? 1) - 1, 0)
                self.selected = entries[next].url
                scroll.scrollTo(entries[next].url)
            }
            return nil
        }
    }

    func rename(_ entry: Entry, draft: String? = nil, failure: String? = nil) {
        guard let window = NSApp.mainWindow, window.attachedSheet == nil else { return }
        let dialog = NSAlert()
        dialog.messageText = "名前の変更"
        dialog.informativeText = failure ?? entry.name
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 360, height: 26))
        field.stringValue = draft ?? entry.name
        field.usesSingleLineMode = true
        dialog.accessoryView = field
        dialog.addButton(withTitle: "変更").keyEquivalent = "\r"
        dialog.addButton(withTitle: "キャンセル").keyEquivalent = "\u{1b}"
        dialog.window.initialFirstResponder = field
        dialog.beginSheetModal(for: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            let name = field.stringValue
            do {
                try entry.rename(to: name)
                if entry.folder { self.favorites.renamed(entry.url, to: name) }
                self.go(self.current, .refresh)
            } catch {
                DispatchQueue.main.async {
                    self.rename(entry, draft: name, failure: error.localizedDescription)
                }
            }
        }
        dialog.window.makeFirstResponder(field)
        if draft == nil { field.currentEditor()?.selectedRange = entry.selection }
    }

    @Published var showingStorage = false
    @Published var volume: VolumeSpace?
    @Published var busy = false
    @Published var error: String?
    @Published var search = ""
    private var request: Task<Void, Never>?

    func submit() {
        guard let url = Destination.parse(path, from: current) else {
            error = "Mac内のパスを入力してください。"; return
        }
        go(url)
    }

    func go(_ url: URL, _ move: Move = .visit) {
        request?.cancel()
        busy = true
        let showHidden = hidden, showFolders = hiddenFolders, sortOrder = order
        request = Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try Destination.read(url, hidden: showHidden, hiddenFolders: showFolders, order: sortOrder) }
            }.value
            guard !Task.isCancelled else { return }
            busy = false
            switch result {
            case .success(.directory(let folder, let entries)):
                if current.path != folder.path {
                    switch move {
                    case .visit: back.append(current); forward.removeAll()
                    case .back: _ = back.popLast(); forward.append(current)
                    case .forward: _ = forward.popLast(); back.append(current)
                    case .refresh: break
                    }
                    search = ""
                }
                volume = nil
                current = folder
                path = folder.path
                selected = nil
                rows = entries
                let capacity = await VolumeSpace.read(folder)
                if !Task.isCancelled { volume = capacity }
            case .success(.file(let file)):
                path = current.path
                if move == .visit {
                    NSWorkspace.shared.open(file, configuration: .init()) { _, failure in
                        if let failure {
                            Task { @MainActor in self.error = failure.localizedDescription }
                        }
                    }
                } else { error = "フォルダを開けませんでした。" }
            case .failure(let failure):
                // macOS can restrict direct reads of the user's Trash.
                if url.path == FileOperations.trash.path, NSWorkspace.shared.open(FileOperations.trash) {
                    path = current.path
                } else {
                    error = failure.localizedDescription
                }
            }
        }
    }
}

struct Browser: View {
    @Binding var showAngler: Bool
    @ObservedObject var model: Explorer
    @FocusState private var editing: Bool
    func nav(_ name: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(width: 26, height: 28).contentShape(Rectangle())
        }.buttonStyle(.plain).help(name).accessibilityLabel(name)
    }
    var bar: some View {
        HStack(spacing: 6) {
            nav("戻る", "chevron.left") { if let url = model.back.last { model.go(url, .back) } }
                .disabled(model.back.isEmpty).keyboardShortcut("[")
            nav("進む", "chevron.right") { if let url = model.forward.last { model.go(url, .forward) } }
                .disabled(model.forward.isEmpty).keyboardShortcut("]")
            nav("上の階層", "arrow.up") { model.go(model.current.deletingLastPathComponent()) }
                .disabled(model.current.path == "/").keyboardShortcut(.upArrow)
            HStack {
                nav("パスを選択（⌘L）", "folder") {
                    editing = true
                    DispatchQueue.main.async { NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil) }
                }.foregroundStyle(Color.accentColor).keyboardShortcut("l")
                TextField("パスを入力", text: $model.path)
                    .textFieldStyle(.plain).focused($editing)
                    .onSubmit { editing = false; model.submit() }
                    .onExitCommand { model.path = model.current.path; editing = false }
                nav("移動", "arrow.right.circle.fill") { editing = false; model.submit() }
                    .foregroundStyle(Color.accentColor)
            }.padding(.horizontal, 6).padding(.vertical, 3)
                .background(.background, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(editing ? Color.accentColor : Color.secondary.opacity(0.25)))
            nav("このフォルダに貼り付け（⌘V）", "doc.on.clipboard") { model.paste(into: model.current) }
            nav("更新", "arrow.clockwise") { model.go(model.current, .refresh) }.keyboardShortcut("r")
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("名前で絞り込み", text: $model.search).textFieldStyle(.plain)
                if !model.search.isEmpty {
                    Button { model.search = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain)
                }
            }.padding(9).frame(width: 156).background(.quaternary, in: RoundedRectangle(cornerRadius: 9))
        }.padding(12)
    }
    private func heading(_ column: EntryOrder.Column, width: CGFloat? = nil) -> some View {
        let active = model.order.column == column
        let direction = model.order.ascending ? "昇順" : "降順"
        return Button {
            model.sort(by: column)
        } label: {
            HStack(spacing: 5) {
                Text(column.rawValue)
                if active {
                    Image(systemName: model.order.ascending ? "arrow.up" : "arrow.down")
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: column == .size ? .trailing : .leading)
            .frame(width: width)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(active ? Color.accentColor : Color.secondary)
        .accessibilityValue(active ? direction : "")
        .help(column.rawValue + "で並べ替え" + (active ? "（現在は" + direction + "）" : ""))
        .disabled(model.busy)
    }

    private func place(_ title: String, _ symbol: String, _ url: URL) -> some View {
        Button { model.go(url) } label: {
            HStack(spacing: 9) {
                Image(systemName: symbol).foregroundStyle(Color.accentColor).frame(width: 19)
                Text(title).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
            }.padding(9).contentShape(Rectangle())
                .background(model.current.path == url.path ? Color.accentColor.opacity(0.14) : .clear,
                            in: RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(.plain).help(url.path)
    }

    var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    Text("よく使う場所").font(.caption.bold())
                        .foregroundStyle(.secondary).padding(.leading, 10).padding(.top, 16)
                    ForEach(commonPlaces, id: \.2) { item in
                        place(item.0, item.1, item.2)
                    }
                    ForEach(model.favorites.paths, id: \.self) { path in
                        let url = URL(fileURLWithPath: path, isDirectory: true)
                        place(url.lastPathComponent, "folder", url)
                            .contextMenu {
                                Button("よく使う場所から外す") { model.favorites.remove(url) }
                            }
                    }
                    Text("このMac").font(.caption.bold())
                        .foregroundStyle(.secondary).padding(.leading, 10).padding(.top, 16)
                    ForEach(macPlaces, id: \.2) { item in
                        place(item.0, item.1, item.2)
                            .help(item.2 == FileOperations.trash ? "ゴミ箱" : item.2.path)
                    }
                }.padding(.bottom, 8)
            }
            Toggle("チョウチンアンコウ", isOn: $showAngler)
                .toggleStyle(.switch).controlSize(.small)
                .help("マウスに合わせて泳ぐ魚を表示")
                .padding(.horizontal, 8).padding(.bottom, 12)
        }.padding(.horizontal, 10).frame(width: 204).background(.bar)
    }
    var body: some View {
        let entries = model.filtered
        VStack(spacing: 0) {
            bar
            Divider()
            HStack(spacing: 0) {
                sidebar
                Divider()
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        heading(.name)
                        heading(.modified, width: 150)
                        heading(.size, width: 85)
                    }.font(.caption.bold()).padding(.horizontal, 22)
                    Divider()
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                ForEach(entries) { entry in
                                    FileRow(entry: entry, selected: model.selected == entry.url,
                                            open: { model.go(entry.url) }, rename: { model.rename(entry) },
                                            favorites: $model.favorites, model: model)
                                        .onHover { inside in
                                            if inside { model.selected = entry.url }
                                        }
                                        .id(entry.url)
                                }
                            }.padding(.horizontal, 10)
                        }.id(model.current)
                        .contextMenu {
                            Button("貼り付け") { model.paste(into: model.current) }
                        }
                        .overlay {
                            if model.busy { ProgressView() }
                            else if entries.isEmpty {
                                Text(model.search.isEmpty ? "このフォルダは空です" : "一致する項目がありません").foregroundStyle(.secondary).allowsHitTesting(false)
                            }
                        }
                        .onChange(of: model.order) { _, _ in
                            if let first = entries.first { proxy.scrollTo(first.url, anchor: .top) }
                        }
                        .onAppear { model.startKeys(scroll: proxy) }
                        .onDisappear { model.stopKeys() }
                    }
                    Divider()
                    HStack(spacing: 12) {
                        Image(systemName: "internaldrive").foregroundStyle(.secondary)
                        if let volume = model.volume {
                            Text("空き \(Entry.sizeText(volume.free)) / \(Entry.sizeText(volume.total))")
                                .monospacedDigit().fixedSize()
                            ProgressView(value: Double(max(0, volume.total - volume.free)), total: Double(volume.total))
                                .frame(maxWidth: 160).help("ドライブの使用率")
                        } else {
                            Text("空き容量を取得できません").foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button { model.showingStorage = true } label: {
                            Label("容量を調べる", systemImage: "chart.bar.xaxis")
                        }.disabled(model.busy)
                    }.padding(.horizontal, 18).padding(.vertical, 8)
                    Divider()
                    HStack {
                        Text("\(entries.count) 項目")
                        Spacer()
                        Text("↑ ↓ で選択・F2 で名前変更")
                        Spacer()
                        Toggle("隠しフォルダ", isOn: $model.hiddenFolders)
                            .onChange(of: model.hiddenFolders) { _, _ in model.go(model.current, .refresh) }
                        Toggle("隠しファイル", isOn: $model.hidden)
                            .onChange(of: model.hidden) { _, _ in model.go(model.current, .refresh) }
                    }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 18).padding(.vertical, 9)
                }.background(.background)
            }
        }.onAppear {
            model.favorites = Favorites()
            model.go(model.current, .refresh)
        }
        .disabled(model.working != nil)
        .overlay {
            if let message = model.working {
                ProgressView(message).padding(22).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .modifier(AnglerTrail(enabled: showAngler && !model.showingStorage))
        .sheet(isPresented: $model.showingStorage) {
            StorageSheet(directory: model.current) { url in
                model.showingStorage = false
                model.go(url)
            }
        }
        .alert("操作を完了できませんでした", isPresented: Binding(get: { model.error != nil }, set: { _ in model.error = nil })) {
            Button("OK") { model.error = nil }
        } message: { Text(model.error ?? "") }
    }
}

struct FileRow: View {
    let entry: Entry
    let selected: Bool
    let open: () -> Void
    let rename: () -> Void
    @Binding var favorites: Favorites
    let model: Explorer
    var body: some View {
        let media = MediaFile(entry)
        Button(action: open) {
            HStack(spacing: 8) {
                let name = Text(entry.name).lineLimit(1).truncationMode(.middle)
                if let media {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            MediaThumbnail(media: media)
                            name.frame(idealWidth: 120, maxWidth: .infinity, alignment: .leading)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            MediaThumbnail(media: media)
                            name
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
                } else {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: entry.url.path)).resizable().frame(width: 24, height: 24)
                    name.frame(maxWidth: .infinity, alignment: .leading)
                }
                Text(entry.modifiedText).monospacedDigit()
                    .frame(width: 150, alignment: .leading).foregroundStyle(.secondary)
                HStack(spacing: 5) {
                    if let size = entry.displaySize {
                        Text(size.value).monospacedDigit()
                        Text(size.unit).frame(width: 23, alignment: .leading)
                    } else {
                        Text("—")
                    }
                }.frame(width: 85, alignment: .trailing).foregroundStyle(.secondary)
            }.padding(.horizontal, 12).frame(minHeight: 40).contentShape(Rectangle())
                .background(selected ? Color.accentColor.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 7))
        }.buttonStyle(.plain).help(entry.name)
        .opacity(model.isCut(entry.url) ? 0.5 : 1)
        .contextMenu {
            Button("開く", action: open)
            if entry.folder {
                if commonPlaces.contains(where: { $0.2.path == entry.url.path }) {
                    Button("よく使う場所に登録済み") {}.disabled(true)
                } else if favorites.paths.contains(entry.url.standardized.path) {
                    Button("よく使う場所から外す") { favorites.remove(entry.url) }
                } else {
                    Button("よく使う場所に追加") { favorites.add(entry.url) }
                }
            }
            Divider()
            Button("コピー") { model.copy(entry, cut: false) }
            Button("カット") { model.copy(entry, cut: true) }
                .disabled(entry.url.path == FileOperations.trash.path)
            if entry.folder {
                Button("このフォルダに貼り付け") { model.paste(into: entry.url) }
            } else {
                Button("貼り付け") { model.paste(into: model.current) }
            }
            Divider()
            Button("名前の変更", action: rename)
            Button("パスをコピー") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(entry.url.path, forType: .string)
            }
            if !FileOperations.inTrash(entry.url) {
                Divider()
                Button("ゴミ箱に移動", role: .destructive) { model.discard(entry) }
            }
        }
    }
}

@MainActor private final class ScanState: ObservableObject {
    @Published var report: StorageReport?
    @Published var status = "集計中…"
    @Published var failed = false

    func load(_ url: URL) async {
        do {
            report = try await StorageReport.scan(url) { count, name in
                self.status = "\(count) 項目を確認中  ·  \(name)"
            }
        } catch is CancellationError {
            return
        } catch {
            failed = true
            status = error.localizedDescription
        }
    }
}

private struct StorageSheet: View {
    let directory: URL
    let open: (URL) -> Void
    @StateObject private var scan = ScanState()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("ディスク使用量").font(.title2.bold())
            Text(directory.path).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
            Divider()
            if let report = scan.report {
                let largest = max(1, report.items.first?.bytes ?? 0)
                if report.items.isEmpty {
                    Text("このフォルダは空です").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(report.items) { item in
                                HStack {
                                    Image(systemName: item.browsable ? "folder.fill" : "doc")
                                        .foregroundStyle(item.browsable ? Color.accentColor : .secondary)
                                    Text(item.id.lastPathComponent).lineLimit(1).truncationMode(.middle)
                                        .frame(maxWidth: .infinity, alignment: .leading).help(item.id.path)
                                    ProgressView(value: Double(item.bytes), total: Double(largest))
                                        .frame(width: 130)
                                    Text((item.partial ? "≥ " : "") + Entry.sizeText(item.bytes))
                                        .monospacedDigit().frame(width: 100, alignment: .trailing)
                                    if item.browsable {
                                        Button("開く") { open(item.id) }.controlSize(.small)
                                    } else { Color.clear.frame(width: 50, height: 1) }
                                }.frame(height: 34).padding(.trailing, 8)
                            }
                        }
                    }
                }
                if report.skipped > 0 {
                    Text("アクセス不可・別ボリュームなどで \(report.skipped) 件を除外。≥ は集計できた分です。")
                        .foregroundStyle(.orange).font(.caption)
                }
            } else {
                VStack(spacing: 14) {
                    if !scan.failed { ProgressView() }
                    Text(scan.status).lineLimit(2).truncationMode(.middle)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            HStack {
                Text("隠し項目を含む使用量の概算です。棒の長さは最大の項目を基準にしています。")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(scan.report == nil && !scan.failed ? "キャンセル" : "閉じる") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }.padding(22).frame(width: 640, height: 470)
            .task { await scan.load(directory) }
    }
}
