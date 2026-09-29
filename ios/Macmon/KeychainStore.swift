//
//  KeychainStore.swift
//  看板密码的持久化。
//
//  存 Keychain 而不是 UserDefaults: 这个密码在服务器上是**全权限**
//  (能读所有历史、能删设备), UserDefaults 是明文 plist,
//  备份和越狱场景下都能被直接读走。
//

import Foundation
import Security

enum KeychainStore {
    private static let service = "com.macmon.ios"
    private static let account = "dashboard-password"

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    /// 传空字符串等于删除
    static func save(_ value: String) {
        SecItemDelete(baseQuery as CFDictionary)
        guard !value.isEmpty, let data = value.data(using: .utf8) else { return }

        var query = baseQuery
        query[kSecValueData as String] = data
        // AfterFirstUnlock 而不是 WhenUnlocked: 后台刷新时设备可能还锁着,
        // 锁着读不到密码会让整个刷新链路失败
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(query as CFDictionary, nil)
    }

    static func read() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
