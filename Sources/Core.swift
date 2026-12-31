import Foundation
import CryptoKit
import Vision
import CoreImage
import ImageIO

enum Algo: String, Codable, CaseIterable { case sha1 = "SHA1", sha256 = "SHA256", sha512 = "SHA512" }

struct Account: Codable, Identifiable, Equatable {
    var id = UUID()
    var issuer: String
    var name: String
    var secret: Data
    var algo: Algo = .sha1
    var digits = 6
    var period = 30

    func code(at date: Date) -> String {
        var counter = UInt64(max(0, date.timeIntervalSince1970) / Double(period)).bigEndian
        let msg = Data(bytes: &counter, count: 8)
        let key = SymmetricKey(data: secret)
        let mac: [UInt8]
        switch algo {
        case .sha1: mac = Array(HMAC<Insecure.SHA1>.authenticationCode(for: msg, using: key))
        case .sha256: mac = Array(HMAC<SHA256>.authenticationCode(for: msg, using: key))
        case .sha512: mac = Array(HMAC<SHA512>.authenticationCode(for: msg, using: key))
        }
        let o = Int(mac[mac.count - 1] & 15)
        let v = (UInt32(mac[o] & 0x7f) << 24) | (UInt32(mac[o+1]) << 16) | (UInt32(mac[o+2]) << 8) | UInt32(mac[o+3])
        var mod: UInt32 = 1
        for _ in 0..<digits { mod *= 10 }
        let s = String(v % mod)
        return String(repeating: "0", count: digits - s.count) + s
    }
    func remaining(at date: Date) -> Double {
        Double(period) - date.timeIntervalSince1970.truncatingRemainder(dividingBy: Double(period))
    }
    func sameKey(as o: Account) -> Bool {
        secret == o.secret && issuer == o.issuer && name == o.name && algo == o.algo && digits == o.digits && period == o.period
    }
}

struct ImportError: LocalizedError {
    let errorDescription: String?
    init(_ s: String) { errorDescription = s }
}

struct ImportResult {
    var accounts: [Account] = []
    var skipped = 0
    var batchIndex = 0
    var batchSize = 1
}

func base32Decode(_ text: String) -> Data? {
    let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
    var buffer: UInt32 = 0, bits = 0
    var out = Data()
    for ch in text.uppercased() where ch != " " && ch != "-" && ch != "=" {
        guard let i = alphabet.firstIndex(of: ch) else { return nil }
        buffer = ((buffer << 5) | UInt32(i)) & 0xFFFF
        bits += 5
        if bits >= 8 { bits -= 8; out.append(UInt8((buffer >> UInt32(bits)) & 0xFF)) }
    }
    return out.isEmpty ? nil : out
}

private struct Proto {
    let bytes: [UInt8]
    var pos = 0
    enum Value { case int(UInt64), data(Data) }

    mutating func varint() throws -> UInt64 {
        var r: UInt64 = 0, shift: UInt64 = 0
        while pos < bytes.count, shift < 64 {
            let b = bytes[pos]; pos += 1
            r |= UInt64(b & 0x7f) << shift
            if b & 0x80 == 0 { return r }
            shift += 7
        }
        throw ImportError("二维码数据不完整")
    }
    mutating func next() throws -> (UInt64, Value)? {
        guard pos < bytes.count else { return nil }
        let tag = try varint()
        switch tag & 7 {
        case 0: return (tag >> 3, .int(try varint()))
        case 2:
            let n = try varint()
            guard n <= UInt64(bytes.count - pos) else { throw ImportError("二维码数据不完整") }
            let d = Data(bytes[pos..<pos + Int(n)]); pos += Int(n)
            return (tag >> 3, .data(d))
        default: throw ImportError("无法识别的二维码数据")
        }
    }
}

private func splitLabel(_ label: String, issuer: String) -> (String, String) {
    let parts = label.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
    if parts.count == 2, issuer.isEmpty || parts[0] == issuer { return (parts[0], parts[1]) }
    return (issuer, label)
}

func parseOTP(_ text: String) throws -> ImportResult {
    guard let c = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
          let scheme = c.scheme?.lowercased() else { throw ImportError("这不是验证码二维码") }
    let q = Dictionary((c.queryItems ?? []).map { ($0.name.lowercased(), $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
    if scheme == "otpauth-migration" {
        guard let raw = q["data"], let data = Data(base64Encoded: raw.replacingOccurrences(of: " ", with: "+"))
        else { throw ImportError("谷歌导出二维码无法解析") }
        return try parseMigration(data)
    }
    guard scheme == "otpauth" else { throw ImportError("这不是验证码二维码") }
    guard c.host?.lowercased() == "totp" else { throw ImportError("只支持按时间变化的验证码（TOTP）") }
    guard let secret = base32Decode(q["secret"] ?? "") else { throw ImportError("密钥格式不正确") }
    let algoText = (q["algorithm"] ?? "SHA1").uppercased()
    guard let algo = Algo(rawValue: algoText) else { throw ImportError("不支持的算法：\(algoText)") }
    guard let digits = Int(q["digits"] ?? "6"), (6...8).contains(digits),
          let period = Int(q["period"] ?? "30"), (1...3600).contains(period) else { throw ImportError("验证码参数不正确") }
    let (issuer, name) = splitLabel(String(c.path.drop(while: { $0 == "/" })), issuer: q["issuer"] ?? "")
    return ImportResult(accounts: [Account(issuer: issuer, name: name, secret: secret, algo: algo, digits: digits, period: period)])
}

private func parseMigration(_ data: Data) throws -> ImportResult {
    var r = ImportResult()
    var p = Proto(bytes: Array(data))
    while let (field, value) = try p.next() {
        switch (field, value) {
        case (1, .data(let d)):
            var e = Proto(bytes: Array(d))
            var secret = Data(), name = "", issuer = "", algo: UInt64 = 1, digits: UInt64 = 1, type: UInt64 = 2
            while let (f, v) = try e.next() {
                switch (f, v) {
                case (1, .data(let x)): secret = x
                case (2, .data(let x)): name = String(decoding: x, as: UTF8.self)
                case (3, .data(let x)): issuer = String(decoding: x, as: UTF8.self)
                case (4, .int(let x)): algo = x
                case (5, .int(let x)): digits = x
                case (6, .int(let x)): type = x
                default: break
                }
            }
            let algos: [UInt64: Algo] = [0: .sha1, 1: .sha1, 2: .sha256, 3: .sha512]
            guard type != 1, !secret.isEmpty, let a = algos[algo] else { r.skipped += 1; continue }
            let (i, n) = splitLabel(name, issuer: issuer)
            r.accounts.append(Account(issuer: i, name: n, secret: secret, algo: a, digits: digits == 2 ? 8 : 6))
        case (3, .int(let x)): r.batchSize = Int(clamping: x)
        case (4, .int(let x)): r.batchIndex = Int(clamping: x)
        default: break
        }
    }
    guard !r.accounts.isEmpty || r.skipped > 0 else { throw ImportError("二维码里没有账号") }
    return r
}

func readQRCodes(_ image: CGImage) -> [String] {
    let req = VNDetectBarcodesRequest()
    req.symbologies = [.qr]
    try? VNImageRequestHandler(cgImage: image).perform([req])
    let found = (req.results ?? []).compactMap(\.payloadStringValue)
    if !found.isEmpty { return Array(Set(found)) }
    let det = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
    return Array(Set((det?.features(in: CIImage(cgImage: image)) ?? []).compactMap { ($0 as? CIQRCodeFeature)?.messageString }))
}

func loadImage(_ data: Data) -> CGImage? {
    guard let s = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(s, 0, nil)
}
