import Foundation
import Security

/// Small secrets in the Keychain (Google tokens, API keys): this device only, readable after first
/// unlock so a command processed with the phone locked can still reach Gmail.
enum SecretStore {
    private static let service = "openlisten.secrets"

    static func data(_ account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    static func set(_ data: Data?, for account: String) {
        let match: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(match as CFDictionary)
        guard let data else { return }
        var item = match
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        item[kSecValueData as String] = data
        SecItemAdd(item as CFDictionary, nil)
    }

    static func string(_ account: String) -> String? {
        data(account).map { String(decoding: $0, as: UTF8.self) }
    }

    static func setString(_ value: String?, for account: String) {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines)
        set(trimmed.flatMap { $0.isEmpty ? nil : Data($0.utf8) }, for: account)
    }
}
