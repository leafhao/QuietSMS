#if os(iOS)
    import Foundation
    import Security

    enum CallVault {
        private static var query: [String: Any] {
            var q: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: "com.longfeihao.quietsms.calls",
                kSecAttrAccount as String: "directory.v1",
                kSecAttrSynchronizable as String: false,
            ]
            #if targetEnvironment(simulator)
                if ProcessInfo.processInfo.arguments.contains("-ui-test") {
                    q[kSecAttrAccount as String] = "ui-test-directory"
                } else if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
                    q[kSecAttrAccount as String] = "unit-test-directory"
                }
            #else
                q[kSecAttrAccessGroup as String] =
                    Bundle.main.object(forInfoDictionaryKey: "CallsGroup") as? String
            #endif
            return q
        }
        static func read() throws -> Data? {
            var q = query
            q[kSecReturnData as String] = true
            var raw: CFTypeRef?
            let code = SecItemCopyMatching(q as CFDictionary, &raw)
            if code == errSecItemNotFound { return nil }
            guard code == errSecSuccess, let bytes = raw as? Data else {
                throw CallIssue("电话目录暂不可读（\(code)），请解锁后重试。")
            }
            return bytes
        }
        static func load() throws -> CallDirectory {
            if let data = try read() { return try CallDirectory.unpack(data) }
            return try CallDirectory(CallConfig().entries(seed: PhoneSeed.load()))
        }
        #if !PHONE_ONLY
            static func write(_ data: Data) throws {
                let fields: [String: Any] = [
                    kSecValueData as String: data,
                    kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
                ]
                var code = SecItemUpdate(query as CFDictionary, fields as CFDictionary)
                if code == errSecItemNotFound {
                    code = SecItemAdd(query.merging(fields) { $1 } as CFDictionary, nil)
                }
                guard code == errSecSuccess, try read() == data else {
                    throw CallIssue("无法保存电话目录（\(code)），请解锁后重试。")
                }
            }
        #endif
    }
#endif
