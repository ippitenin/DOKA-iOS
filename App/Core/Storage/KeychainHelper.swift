import Foundation
import Security

/// Ключи сетевых сервисов в Связке ключей телефона.
enum KeychainHelper {
    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.pitenin.doka",
         kSecAttrAccount as String: account]
    }

    static func get(_ account: String) -> String? {
        var query = query(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data,
              let key = String(data: data, encoding: .utf8), !key.isEmpty else { return nil }
        return key
    }

    static func set(_ key: String, for account: String) -> Bool {
        let query = query(account)
        let value = [kSecValueData as String: Data(key.utf8)]
        var status = SecItemUpdate(query as CFDictionary, value as CFDictionary)
        if status != errSecSuccess {
            // Не только «не найден»: запись могла остаться от сборки с другой
            // подписью, обновить её нельзя, а создать заново можно.
            SecItemDelete(query as CFDictionary)
            status = SecItemAdd(query.merging(value) { $1 } as CFDictionary, nil)
        }
        if status != errSecSuccess { systemLog("ключ не сохранился, код \(status)") }
        return status == errSecSuccess
    }
}
