import SwiftUI
import Security

enum Keychain {
    private static func query(_ service: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "accounts"]
    }
    static func read(_ service: String) -> (OSStatus, Data?) {
        var q = query(service); q[kSecReturnData] = true
        var out: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        return (status, out as? Data)
    }
    static func write(_ service: String, _ data: Data) -> OSStatus {
        let status = SecItemUpdate(query(service) as CFDictionary, [kSecValueData: data, kSecAttrLabel: "tt Auth"] as CFDictionary)
        guard status == errSecItemNotFound else { return status }
        var q = query(service); q[kSecValueData] = data; q[kSecAttrLabel] = "tt Auth"
        return SecItemAdd(q as CFDictionary, nil)
    }
    static func delete(_ service: String) -> OSStatus { SecItemDelete(query(service) as CFDictionary) }

    /// `--keychain-write` then `--keychain-read` in a second process proves data survives a restart.
    /// Uses its own entry, never the real accounts.
    static func runSelfTestIfRequested() {
        let service = "local.liuli.authenticator.selftest", args = CommandLine.arguments
        if args.contains("--keychain-write") {
            let a = write(service, Data("first".utf8)), b = write(service, Data("second".utf8))
            print(a == 0 && b == 0 ? "通过 钥匙串写入和更新" : "失败 钥匙串写入（\(a), \(b)）"); exit(a == 0 && b == 0 ? 0 : 1)
        }
        if args.contains("--keychain-read") {
            let (status, data) = read(service), removed = delete(service)
            let ok = status == 0 && data == Data("second".utf8) && removed == 0
            print(ok ? "通过 重启后钥匙串读取和清理" : "失败 钥匙串读取（\(status), \(removed)）"); exit(ok ? 0 : 1)
        }
    }
}

@MainActor final class Store: ObservableObject {
    @Published private(set) var accounts: [Account] = []
    @Published var message: String?
    @Published private(set) var loadFailed = false
    let demo = CommandLine.arguments.contains("--demo")
    private let service = "local.liuli.authenticator"

    init() { demo ? loadDemo() : load() }

    private func loadDemo() {
        accounts = [("GitHub", "demo@example.com"), ("Google", "demo@example.com"), ("Notion", "工作"),
                    ("Discord", "demo"), ("Figma", "design@example.com"), ("Dropbox", "demo@example.com")]
            .map { Account(issuer: $0.0, name: $0.1, secret: Data(("demo-" + $0.0).utf8)) }
    }

    func load() {
        let (status, data) = Keychain.read(service)
        if status == errSecItemNotFound { loadFailed = false; return }
        if status == errSecSuccess, let d = data, let a = try? JSONDecoder().decode([Account].self, from: d) {
            accounts = a; loadFailed = false; return
        }
        loadFailed = true   // Never overwrite data that could not be read.
        message = "无法读取钥匙串（\(status)），已暂停修改，原数据没有变动。"
    }

    @discardableResult private func commit(_ new: [Account]) -> Bool {
        if demo { accounts = new; return true }
        guard !loadFailed else { message = "钥匙串尚未解锁，暂时不能修改。"; return false }
        guard let data = try? JSONEncoder().encode(new) else { message = "保存失败"; return false }
        let status = Keychain.write(service, data)
        guard status == errSecSuccess else { message = "没有保存成功，钥匙串错误 \(status)"; return false }
        accounts = new
        return true
    }

    func importImages(_ images: [Data]) {
        var texts: [String] = [], unreadable = 0
        for d in images {
            let codes = loadImage(d).map(readQRCodes) ?? []
            if codes.isEmpty { unreadable += 1 }
            texts += codes
        }
        importTexts(texts, unreadable: unreadable)
    }

    func importTexts(_ texts: [String], unreadable: Int = 0) {
        var new = accounts, added = 0, dup = 0, skipped = 0, notes: [String] = []
        var batches = Set<Int>(), total = 1
        for t in texts {
            do {
                let r = try parseOTP(t)
                skipped += r.skipped; batches.insert(r.batchIndex); total = max(total, r.batchSize)
                for a in r.accounts {
                    if new.contains(where: { $0.sameKey(as: a) }) { dup += 1 } else { new.append(a); added += 1 }
                }
            } catch { notes.append(error.localizedDescription) }
        }
        if added > 0, !commit(new) { return }
        var parts = ["已导入 \(added) 个账号"]
        if dup > 0 { parts.append("\(dup) 个已存在") }
        if skipped > 0 { parts.append("\(skipped) 个类型不支持，未导入") }
        if unreadable > 0 { parts.append("\(unreadable) 张图片没有识别到二维码") }
        if total > batches.count { parts.append("谷歌共导出 \(total) 张二维码，这次读到 \(batches.count) 张，请确认其余的也已导入") }
        message = (parts + notes).joined(separator: "\n")
    }

    func add(_ a: Account) -> Bool { commit(accounts + [a]) }
    func delete(_ a: Account) { commit(accounts.filter { $0.id != a.id }) }
}
