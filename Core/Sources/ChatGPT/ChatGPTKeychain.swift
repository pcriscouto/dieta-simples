import Foundation
import Security

public protocol ChatGPTStore: Sendable {
    /// `nil` quando ninguém entrou ainda.
    func load() throws -> ChatGPTVault?
    func save(_ vault: ChatGPTVault) throws
}

/// Só neste iPhone: não vai para o iCloud nem para outro aparelho.
public struct ChatGPTKeychain: ChatGPTStore {
    private var query: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword, kSecAttrService: "com.liferoutine.dietasimples.chatgpt",
            kSecAttrAccount: "login", kSecAttrSynchronizable: false,
        ]
    }

    public init() {}

    public func load() throws -> ChatGPTVault? {
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query.merging([kSecReturnData: true]) { $1 } as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw ChatGPTFailure.keychain }
        // Um registro que não dá para ler só custa entrar de novo.
        return try? JSONDecoder().decode(ChatGPTVault.self, from: data)
    }

    public func save(_ vault: ChatGPTVault) throws {
        let values: [CFString: Any] = [
            kSecValueData: try JSONEncoder().encode(vault),
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]
        var status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound { status = SecItemAdd(query.merging(values) { $1 } as CFDictionary, nil) }
        guard status == errSecSuccess else { throw ChatGPTFailure.keychain }
    }
}
