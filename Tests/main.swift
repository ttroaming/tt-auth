import Foundation
import CoreImage
import Vision
setbuf(stdout, nil)
var failed = 0
func check(_ ok: Bool, _ n: String) { print(ok ? "通过" : "失败", n); if !ok { failed += 1 } }
// RFC 6238 Appendix B
let seeds: [(Algo, String, [String])] = [
 (.sha1, "12345678901234567890", ["94287082","07081804","14050471","89005924","69279037","65353130"]),
 (.sha256, "12345678901234567890123456789012", ["46119246","68084774","67062674","91819424","90698825","77737706"]),
 (.sha512, "1234567890123456789012345678901234567890123456789012345678901234", ["90693936","25091201","99943326","93441116","38618901","47863826"])]
for (al, s, want) in seeds {
    let a = Account(issuer: "", name: "", secret: Data(s.utf8), algo: al, digits: 8)
    let got = [59.0, 1111111109, 1111111111, 1234567890, 2000000000, 20000000000].map { a.code(at: Date(timeIntervalSince1970: $0)) }
    check(got == want, "RFC 6238 \(al.rawValue)")
}
check(base32Decode("GEZD GNBV gy3tqojqgezdgnbvgy3tqojq") == Data("12345678901234567890".utf8), "Base32")
let u = try parseOTP("otpauth://totp/ACME%20Co:john@example.com?secret=GEZDGNBVGY3TQOJQ&issuer=ACME%20Co&algorithm=SHA256&digits=8&period=60").accounts[0]
check(u.issuer == "ACME Co" && u.name == "john@example.com" && u.digits == 8 && u.period == 60 && u.algo == .sha256, "otpauth 链接")
func f(_ n: UInt8, _ d: Data) -> Data { precondition(d.count < 128); return Data([n << 3 | 2, UInt8(d.count)]) + d }
func v(_ n: UInt8, _ x: UInt8) -> Data { Data([n << 3, x]) }
func entry(_ i: Int, type: UInt8 = 2) -> Data { f(1, f(1, Data((0..<20).map { UInt8(($0 * 37 + i * 91) & 255) })) + f(2, Data("服务\(i):user\(i)@example.com".utf8)) + f(3, Data("服务\(i)".utf8)) + v(4, 1) + v(5, 1) + v(6, type)) }
let payload = (0..<10).reduce(Data()) { $0 + entry($1) } + entry(10, type: 1) + v(2, 1) + v(3, 2) + v(4, 0)
var cs = CharacterSet.alphanumerics; cs.insert(charactersIn: "-._~")
let uri = "otpauth-migration://offline?data=" + payload.base64EncodedString().addingPercentEncoding(withAllowedCharacters: cs)!
func verify(_ r: ImportResult) -> Bool { r.accounts.count == 10 && r.skipped == 1 && r.batchSize == 2 && r.accounts[3].issuer == "服务3" && r.accounts[3].name == "user3@example.com" && r.accounts[3].secret == Data((0..<20).map { UInt8(($0 * 37 + 273) & 255) }) }
check(verify(try parseOTP(uri)), "谷歌导出数据，10 个账号")
let fl = CIFilter(name: "CIQRCodeGenerator")!; fl.setValue(Data(uri.utf8), forKey: "inputMessage"); fl.setValue("L", forKey: "inputCorrectionLevel")
let small = fl.outputImage!.cgImage!
let side = small.width * 6 + 80
let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
ctx.setFillColor(gray: 1, alpha: 1); ctx.fill(CGRect(x: 0, y: 0, width: side, height: side))
ctx.interpolationQuality = .none; ctx.draw(small, in: CGRect(x: 40, y: 40, width: side - 80, height: side - 80))
let cg = ctx.makeImage()!
let codes = readQRCodes(cg)
let probe = VNDetectBarcodesRequest(); probe.symbologies = [.qr]
var unavailable = false
do { try VNImageRequestHandler(cgImage: cg).perform([probe]) } catch { unavailable = true }
if codes.isEmpty && unavailable { print("跳过 从图片识别谷歌二维码（当前环境无法使用系统识别服务，请在普通终端运行）") }
else { check(codes.count == 1 && (try? parseOTP(codes[0])).map(verify) == true, "从图片识别谷歌二维码") }
for n in 0..<payload.count { _ = try? parseOTP("otpauth-migration://offline?data=" + payload.prefix(n).base64EncodedString().addingPercentEncoding(withAllowedCharacters: cs)!) }
check((try? parseOTP("https://example.com")) == nil, "拒绝无关和残缺数据")
exit(failed == 0 ? 0 : 1)
