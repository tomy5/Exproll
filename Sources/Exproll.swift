import SwiftUI
import AppKit

@main struct Exproll: App {
    var body: some Scene {
        Window("Exproll", id: "browser") {
            Browser().frame(minWidth: 760, minHeight: 520)
        }.defaultSize(width: 1020, height: 660)
    }
}

private let home = FileManager.default.homeDirectoryForCurrentUser
private let places = [
    ("ホーム", "house", home),
    ("デスクトップ", "desktopcomputer", home.appendingPathComponent("Desktop")),
    ("ダウンロード", "arrow.down.circle", home.appendingPathComponent("Downloads")),
    ("書類", "doc.text", home.appendingPathComponent("Documents")),
    ("ピクチャ", "photo", home.appendingPathComponent("Pictures")),
    ("アプリケーション", "square.grid.2x2", URL(fileURLWithPath: "/Applications")),
    ("ボリューム", "externaldrive", URL(fileURLWithPath: "/Volumes")),
    ("ルート", "internaldrive", URL(fileURLWithPath: "/"))
]

enum Move { case visit, back, forward, refresh }

@MainActor final class Explorer: ObservableObject {
    @Published var current = home
    @Published var path = home.path
    @Published var rows = [Entry]()
    @Published var back = [URL]()
    @Published var forward = [URL]()
    @Published var hidden = false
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
        let showHidden = hidden
        request = Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try Destination.read(url, hidden: showHidden) }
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
                current = folder
                path = folder.path
                rows = entries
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
                error = failure.localizedDescription
            }
        }
    }
}

struct Browser: View {
    @StateObject private var model = Explorer()
    @FocusState private var editing: Bool
    var filtered: [Entry] {
        model.search.isEmpty ? model.rows : model.rows.filter { $0.name.localizedStandardContains(model.search) }
    }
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
    var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(places.indices, id: \.self) { i in
                let item = places[i]
                if i == 0 || i == 5 {
                    Text(i == 0 ? "よく使う場所" : "このMac").font(.caption.bold())
                        .foregroundStyle(.secondary).padding(.leading, 10).padding(.top, 16)
                }
                Button { model.go(item.2) } label: {
                    HStack(spacing: 9) {
                        Image(systemName: item.1).foregroundStyle(Color.accentColor).frame(width: 19)
                        Text(item.0)
                        Spacer()
                    }.padding(9).contentShape(Rectangle())
                        .background(model.current.path == item.2.path ? Color.accentColor.opacity(0.14) : .clear,
                                    in: RoundedRectangle(cornerRadius: 8))
                }.buttonStyle(.plain)
            }
            Spacer()
        }.padding(.horizontal, 10).frame(width: 204).background(.bar)
    }
    var body: some View {
        let entries = filtered
        VStack(spacing: 0) {
            bar
            Divider()
            HStack(spacing: 0) {
                sidebar
                Divider()
                VStack(spacing: 0) {
                    HStack {
                        Text("名前").frame(maxWidth: .infinity, alignment: .leading)
                        Text("変更日").frame(width: 150, alignment: .leading)
                        Text("サイズ").frame(width: 85, alignment: .trailing)
                    }.font(.caption.bold()).foregroundStyle(.secondary).padding(.horizontal, 22).padding(.vertical, 10)
                    Divider()
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(entries) { entry in
                                FileRow(entry: entry) { model.go(entry.url) }
                            }
                        }.padding(.horizontal, 10)
                    }.id(model.current).overlay {
                        if model.busy { ProgressView() }
                        else if entries.isEmpty {
                            Text(model.search.isEmpty ? "このフォルダは空です" : "一致する項目がありません").foregroundStyle(.secondary)
                        }
                    }
                    Divider()
                    HStack {
                        Text("\(entries.count) 項目")
                        Spacer()
                        Toggle("隠しファイルを表示", isOn: $model.hidden)
                            .onChange(of: model.hidden) { _, _ in model.go(model.current, .refresh) }
                    }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 18).padding(.vertical, 9)
                }.background(.background)
            }
        }.onAppear { model.go(model.current, .refresh) }
        .alert("開けませんでした", isPresented: Binding(get: { model.error != nil }, set: { _ in model.error = nil })) {
            Button("OK") { model.error = nil }
        } message: { Text(model.error ?? "") }
    }
}

private typealias RowState<Value> = SwiftUI.State<Value>
struct FileRow: View {
    let entry: Entry
    let open: () -> Void
    @RowState private var hovered = false
    var body: some View {
        Button(action: open) {
            HStack(spacing: 8) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: entry.url.path)).resizable().frame(width: 24, height: 24)
                Text(entry.name).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
                Text(entry.modified?.formatted(date: .numeric, time: .shortened) ?? "—")
                    .frame(width: 150, alignment: .leading).foregroundStyle(.secondary)
                Text(entry.folder ? "—" : entry.size?.formatted(.byteCount(style: .file)) ?? "—")
                    .frame(width: 85, alignment: .trailing).foregroundStyle(.secondary)
            }.padding(.horizontal, 12).frame(height: 40).contentShape(Rectangle())
                .background(hovered ? Color.accentColor.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 7))
        }.buttonStyle(.plain).onHover { hovered = $0 }.help(entry.name)
        .contextMenu {
            Button("開く", action: open)
            Button("パスをコピー") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(entry.url.path, forType: .string)
            }
        }
    }
}
