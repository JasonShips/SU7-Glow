import Foundation
import CryptoKit

enum Bench {
    static let addressKey = "verifiedGlowAddress.v1"
    private static let hashKey = "glowHash.v1"
    static var identifierHash: String {
        UserDefaults.standard.string(forKey: hashKey) ?? ""
    }

    // The four-byte device number is public. This pin prevents accidental
    // selection of a different lamp. It does not authenticate the sender.
    static func hash(for text: String) -> String? {
        let digits = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard digits.utf8.count == 8, digits.allSatisfy({ $0.isHexDigit }),
              let value = UInt32(digits, radix: 16), value != 0, value != UInt32.max
        else { return nil }
        var networkValue = value.bigEndian
        let data = withUnsafeBytes(of: &networkValue) { Data($0) }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func bind(_ value: String?) {
        UserDefaults.standard.removeObject(forKey: addressKey)
        UserDefaults.standard.set(value, forKey: hashKey)
    }
}
