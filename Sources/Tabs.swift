import SwiftUI

@MainActor final class BrowserTabs: ObservableObject {
    @Published private(set) var items: [Explorer]
    @Published private(set) var active: Explorer
    private var monitor: Any?

    init() {
        let first = Explorer()
        items = [first]
        active = first
    }

    func add() {
        guard active.working == nil else { return }
        let next = Explorer()
        next.current = active.current
        next.path = active.current.path
        next.order = active.order
        next.hidden = active.hidden
        next.hiddenFolders = active.hiddenFolders
        items.append(next)
        select(next)
    }

    func select(_ item: Explorer) {
        guard active !== item, active.working == nil else { return }
        active.suspend()
        active = item
    }

    func close(_ item: Explorer) {
        guard active.working == nil, let index = items.firstIndex(where: { $0 === item }) else { return }
        if items.count == 1 {
            NSApp.keyWindow?.performClose(nil)
            return
        }
        if active === item {
            select(items[index + 1 < items.count ? index + 1 : index - 1])
        }
        items.remove(at: index)
    }

    func startKeys() {
        stopKeys()
        // Handle the window's close shortcut before AppKit closes all its tabs.
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let window = event.window, window.isKeyWindow, window.isMainWindow,
                  window.attachedSheet == nil, window.sheetParent == nil,
                  event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command,
                  let key = event.charactersIgnoringModifiers, key == "t" || key == "w" else { return event }
            guard !event.isARepeat else { return nil }
            if key == "t" { self.add() } else { self.close(self.active) }
            return nil
        }
    }

    func stopKeys() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

struct TabbedBrowser: View {
    @Binding var showAngler: Bool
    @StateObject private var tabs = BrowserTabs()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            ForEach(tabs.items) { tab in
                                FolderTab(model: tab, active: tab === tabs.active,
                                          select: { tabs.select(tab) }, close: { tabs.close(tab) })
                                    .id(tab.id)
                            }
                        }
                    }
                    .onChange(of: tabs.active.id) { _, id in proxy.scrollTo(id) }
                }
                Button { tabs.add() } label: {
                    Image(systemName: "plus").frame(width: 28, height: 28).contentShape(Rectangle())
                }.buttonStyle(.plain).help("新規タブ（⌘T）").accessibilityLabel("新規タブ")
            }
            .padding(.horizontal, 10).padding(.vertical, 5).background(.bar)
            Divider()
            Browser(showAngler: $showAngler, model: tabs.active)
                .id(tabs.active.id)
        }
        .onAppear { tabs.startKeys() }
        .onDisappear { tabs.stopKeys() }
    }
}

private struct FolderTab: View {
    @ObservedObject var model: Explorer
    let active: Bool
    let select: () -> Void
    let close: () -> Void

    var body: some View {
        let title = model.current.path == "/" ? "Root" : model.current.lastPathComponent
        HStack(spacing: 2) {
            Button(action: select) {
                HStack(spacing: 6) {
                    Image(systemName: "folder.fill").foregroundStyle(active ? Color.accentColor : .secondary)
                    Text(title).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                }.padding(.leading, 10).frame(height: 30).contentShape(Rectangle())
            }
            .help(model.current.path)
            .accessibilityLabel(title)
            .accessibilityAddTraits(active ? .isSelected : [])
            Button(action: close) {
                Image(systemName: "xmark").font(.caption).frame(width: 24, height: 28).contentShape(Rectangle())
            }.help("タブを閉じる（⌘W）").accessibilityLabel("タブを閉じる")
        }
        .buttonStyle(.plain).frame(width: 168).padding(.trailing, 3)
        .background(active ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.07),
                    in: RoundedRectangle(cornerRadius: 8))
    }
}
