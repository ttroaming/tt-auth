import SwiftUI
import UniformTypeIdentifiers

@main struct LiuliApp: App {
    @StateObject private var store = Store()
    init() { Keychain.runSelfTestIfRequested() }
    var body: some Scene {
        Window("tt Auth", id: "main") {
            ContentView().environmentObject(store)
                .frame(minWidth: 380, minHeight: 420)
                .containerBackground(for: .window) { WindowGlass() }
                .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        }
        .defaultSize(width: 680, height: 560)
        .windowToolbarStyle(.unified)
    }
}

/// Translucent window backdrop that stays active when the window is in the background.
struct WindowGlass: NSViewRepresentable {
    /// Lower lets more of the desktop through; 1 is the plain system material.
    static let strength: CGFloat = 0.6

    final class Backdrop: NSView {
        override init(frame: NSRect) {
            super.init(frame: frame)
            let v = NSVisualEffectView(frame: bounds)
            v.material = .hudWindow
            v.blendingMode = .behindWindow
            v.state = .active
            v.alphaValue = WindowGlass.strength
            v.autoresizingMask = [.width, .height]
            addSubview(v)
        }
        required init?(coder: NSCoder) { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.isOpaque = false
            window?.backgroundColor = .clear
        }
    }
    func makeNSView(context: Context) -> Backdrop { Backdrop() }
    func updateNSView(_ v: Backdrop, context: Context) {}
}

struct ContentView: View {
    @EnvironmentObject var store: Store
    @State private var search = ""
    @State private var picking = false
    @State private var adding = false
    @State private var dropping = false
    @State private var copied: UUID?
    @State private var deleting: Account?

    private var shown: [Account] {
        search.isEmpty ? store.accounts : store.accounts.filter { ($0.issuer + " " + $0.name).localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.accounts.isEmpty { empty } else if shown.isEmpty {
                ContentUnavailableView.search(text: search).frame(maxHeight: .infinity)
            } else { grid }
        }
        .searchable(text: $search, placement: .toolbar, prompt: "搜索")
        .toolbar { ToolbarItem(placement: .primaryAction) { addMenu } }
        .overlay { if dropping { RoundedRectangle(cornerRadius: 22).strokeBorder(.tint, lineWidth: 3).padding(8).allowsHitTesting(false) } }
        .dropDestination(for: URL.self) { urls, _ in read(urls); return true } isTargeted: { dropping = $0 }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.image], allowsMultipleSelection: true) { r in
            switch r {
            case .success(let urls): read(urls)
            case .failure(let e): store.message = e.localizedDescription
            }
        }
        .sheet(isPresented: $adding) { AddView().environmentObject(store) }
        .alert("tt Auth", isPresented: Binding(get: { store.message != nil }, set: { if !$0 { store.message = nil } })) {
            if store.loadFailed { Button("重试") { store.load() } }
            Button("好") {}
        } message: { Text(store.message ?? "") }
        .confirmationDialog("删除“\(deleting.map(title) ?? "")”？", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { a in
            Button("删除", role: .destructive) { store.delete(a) }
            Button("取消", role: .cancel) {}
        } message: { _ in Text("删除后无法恢复。请先确认手机上还有这个验证码。") }
    }

    private var addMenu: some View {
        Menu("添加账号", systemImage: "plus") {
            Button("导入二维码图片…", systemImage: "qrcode") { picking = true }
            Button("粘贴二维码", systemImage: "doc.on.clipboard", action: paste)
            Button("手动输入密钥…", systemImage: "keyboard") { adding = true }
        }
        .menuIndicator(.hidden)
    }

    private var grid: some View {
        TimelineView(.periodic(from: Date(timeIntervalSince1970: 0), by: 1)) { ctx in
            ScrollView {
                GlassEffectContainer(spacing: 4) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 14)], spacing: 14) {
                        ForEach(shown) { a in
                            Card(account: a, title: title(a), date: ctx.date, copied: copied == a.id) { copy(a) }
                                .contextMenu {
                                    Button("复制验证码") { copy(a) }
                                    Button("删除…", role: .destructive) { deleting = a }
                                }
                        }
                    }
                    .padding(.horizontal, 18).padding(.vertical, 10)
                }
            }
        }
    }

    private var empty: some View {
        VStack(spacing: 14) {
            Image(systemName: "qrcode.viewfinder").font(.system(size: 52, weight: .thin)).foregroundStyle(.secondary)
            Text("把二维码图片拖进来").font(.title2.weight(.semibold))
            Text("支持 Google Authenticator 的导出二维码，可以一次拖多张").foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("选择图片…") { picking = true }.buttonStyle(.glassProminent).controlSize(.large).padding(.top, 6)
        }
        .padding(30).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func title(_ a: Account) -> String { a.issuer.isEmpty ? (a.name.isEmpty ? "未命名" : a.name) : a.issuer }

    private func read(_ urls: [URL]) {
        store.importImages(urls.map { u in
            let ok = u.startAccessingSecurityScopedResource()
            defer { if ok { u.stopAccessingSecurityScopedResource() } }
            return (try? Data(contentsOf: u)) ?? Data()
        })
    }
    private func paste() {
        let pb = NSPasteboard.general
        if let s = pb.string(forType: .string), s.lowercased().hasPrefix("otpauth") { store.importTexts([s]) }
        else if let d = pb.data(forType: .png) ?? pb.data(forType: .tiff) { store.importImages([d]) }
        else { store.message = "剪贴板里没有二维码图片" }
    }
    private func copy(_ a: Account) {
        let item = NSPasteboardItem()
        item.setString(a.code(at: .now), forType: .string)
        item.setString("", forType: .init("org.nspasteboard.ConcealedType"))
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([item])
        withAnimation { copied = a.id }
        Task { try? await Task.sleep(for: .seconds(1.4)); if copied == a.id { withAnimation { copied = nil } } }
    }
}

struct Card: View {
    let account: Account, title: String, date: Date, copied: Bool
    let action: () -> Void
    var body: some View {
        let code = account.code(at: date), left = account.remaining(at: date)
        Button(action: action) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.headline).lineLimit(1)
                    if !account.name.isEmpty, account.name != title {
                        Text(account.name).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Text(code.prefix(code.count / 2) + " " + code.suffix(code.count - code.count / 2))
                        .font(.system(size: 29, weight: .medium, design: .rounded)).monospacedDigit()
                        .contentTransition(.numericText()).animation(.snappy, value: code)
                }
                Spacer(minLength: 0)
                ZStack {
                    Circle().stroke(.primary.opacity(0.1), lineWidth: 3)
                    Circle().trim(from: 0, to: left / Double(account.period))
                        .stroke(left <= 5 ? Color.orange : Color.primary.opacity(0.55), style: .init(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90)).animation(.linear(duration: 1), value: left)
                    if copied { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)) }
                    else { Text("\(Int(left.rounded(.up)))").font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
                }
                .frame(width: 34, height: 34)
            }
            .padding(18).frame(maxWidth: .infinity, minHeight: 104, alignment: .leading)
            .contentShape(.rect(cornerRadius: 24))
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))
        .help("点击复制")
        .accessibilityLabel("\(title) \(account.name)，点击复制验证码")
    }
}

struct AddView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var issuer = ""
    @State private var name = ""
    @State private var secret = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("手动添加").font(.title2.weight(.semibold))
            Form {
                TextField("服务名称", text: $issuer)
                TextField("账号", text: $name)
                SecureField("密钥", text: $secret)
            }
            HStack {
                Spacer()
                Button("取消", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("添加") {
                    if let d = base32Decode(secret), store.add(Account(issuer: issuer, name: name, secret: d)) { dismiss() }
                }
                .buttonStyle(.glassProminent).keyboardShortcut(.defaultAction)
                .disabled(issuer.isEmpty || base32Decode(secret) == nil)
            }
        }
        .padding(24).frame(width: 380)
    }
}
