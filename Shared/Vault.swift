#if os(iOS)
    import Foundation
    import Security

    enum Vault {
        static var query: [String: Any] {
            var q: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: "com.longfeihao.quietsms",
                kSecAttrAccount as String: "policy.v3",
                kSecAttrSynchronizable as String: false,
            ]
            #if targetEnvironment(simulator)
                if ProcessInfo.processInfo.arguments.contains("-ui-test") {
                    q[kSecAttrAccount as String] = "test-only"
                }
                if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
                    && !ProcessInfo.processInfo.arguments.contains("-ui-test")
                {
                    q[kSecAttrAccount as String] = "simulator-unit-test"
                }
            #else
                q[kSecAttrAccessGroup as String] =
                    Bundle.main.object(forInfoDictionaryKey: "RulesGroup") as? String
            #endif
            return q
        }
        static func load() throws -> Policy? {
            var q = query
            q[kSecReturnData as String] = true
            q[kSecMatchLimit as String] = kSecMatchLimitOne
            var data: CFTypeRef?
            let result = SecItemCopyMatching(q as CFDictionary, &data)
            if result == errSecItemNotFound { return nil }
            guard result == errSecSuccess, let bytes = data as? Data else {
                throw Problem("暂时无法读取规则（\(result)），请在解锁后重试。")
            }
            return try Policy.decode(bytes)
        }
        #if !FILTER_ONLY
            static func save(_ policy: Policy) throws {
                let value = try policy.encoded()
                let attributes: [String: Any] = [
                    kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
                    kSecValueData as String: value,
                ]
                var result = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
                if result == errSecItemNotFound {
                    result = SecItemAdd(query.merging(attributes) { $1 } as CFDictionary, nil)
                }
                guard result == errSecSuccess else { throw Problem("规则写入失败（\(result)），已保留原配置。") }
            }
        #endif
    }
#endif
