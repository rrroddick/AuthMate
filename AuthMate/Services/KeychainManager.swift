import Foundation
import Security

/// Keeps every TOTP secret in ONE Keychain item (the "vault": a JSON dictionary reference → secret).
///
/// macOS authorises each Keychain item separately and, for ad-hoc signed releases, again after
/// every update: with one item per account the user got one prompt per account. The vault is read
/// once per launch and kept in memory, so there is a single item to authorise.
@MainActor
enum KeychainManager {

    enum KeychainError: Error {
        case unknown(OSStatus)
        case notFound
        /// The vault exists but can't be decoded: never overwrite it
        case corruptedVault
        /// Access was refused: not asked again until `retryAfterDenial()`
        case accessDenied
    }

    private static let vaultQuery: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "AuthMate",
        kSecAttrAccount as String: "AuthMate-Vault"
    ]

    private static var vault: [String: String]?
    /// Accounts that may still have their own item, as saved up to version 1.4.1
    private static var legacyReferences: [String] = []
    private static var deniedAt: Date?

    // MARK: - Public API

    /// Tells the manager which accounts exist, so items saved by older versions can be moved
    /// into the vault the first time a secret is needed.
    static func registerLegacyReferences(_ references: [String]) {
        legacyReferences = references
    }

    static func getSecret(for reference: String) throws -> String {
        guard let secret = try loadVault()[reference] else { throw KeychainError.notFound }
        return secret
    }

    static func saveSecret(_ secret: String, for reference: String) throws {
        // Throws if the existing vault can't be read: writing then would erase the other secrets
        var updated = try loadVault()
        updated[reference] = secret
        try writeVault(updated)
    }

    static func deleteSecret(for reference: String) {
        if var updated = try? loadVault(), updated.removeValue(forKey: reference) != nil {
            try? writeVault(updated)
        }
        legacyReferences.removeAll { $0 == reference }
        SecItemDelete(legacyQuery(reference) as CFDictionary)
    }

    /// Allows one more request after a refusal. Called when the popover is reopened; the delay
    /// keeps the system prompt itself (which can cover the popover) from triggering a loop.
    static func retryAfterDenial() {
        if let deniedAt, Date().timeIntervalSince(deniedAt) > 5 { self.deniedAt = nil }
    }

    // MARK: - Vault

    private static func loadVault() throws -> [String: String] {
        if vault == nil {
            guard deniedAt == nil else { throw KeychainError.accessDenied }
            do {
                if let data = try read(vaultQuery) {
                    guard let decoded = try? JSONDecoder().decode([String: String].self, from: data) else {
                        throw KeychainError.corruptedVault
                    }
                    vault = decoded
                    removeMigratedItems(storedIn: decoded)
                } else {
                    vault = [:]
                }
            } catch {
                deniedAt = Date()
                throw error
            }
        }
        migrateLegacyItems()
        return vault ?? [:]
    }

    private static func writeVault(_ contents: [String: String]) throws {
        let data = try JSONEncoder().encode(contents)
        var status = SecItemUpdate(vaultQuery as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var item = vaultQuery
            item[kSecValueData as String] = data
            item[kSecAttrLabel as String] = "AuthMate"
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError.unknown(status) }
        vault = contents
    }

    // MARK: - Migration from one item per account (≤ 1.4.1)

    /// Copies old items into the vault. The originals stay until a later launch has read them back
    /// from the stored vault (`removeMigratedItems`): losing a 2FA secret is unrecoverable.
    private static func migrateLegacyItems() {
        guard deniedAt == nil, !legacyReferences.isEmpty, let current = vault else { return }

        var updated = current
        var remaining = legacyReferences.filter { current[$0] == nil }
        while let reference = remaining.first {
            do {
                if let data = try read(legacyQuery(reference)), let secret = String(data: data, encoding: .utf8) {
                    updated[reference] = secret
                }
                remaining.removeFirst()
            } catch {
                // Refused: keep what was read so far, resume from here at the next retry
                deniedAt = Date()
                break
            }
        }

        if updated != current {
            do {
                try writeVault(updated)
            } catch {
                // Still usable for this session; the next launch migrates again
                vault = updated
            }
        }
        legacyReferences = remaining
    }

    /// Deletes the old items whose secret is in the vault just read from the Keychain.
    /// Must only be called with stored contents, never with a vault that exists only in memory.
    private static func removeMigratedItems(storedIn stored: [String: String]) {
        for reference in legacyReferences where stored[reference]?.isEmpty == false {
            SecItemDelete(legacyQuery(reference) as CFDictionary)
        }
    }

    private static func legacyQuery(_ reference: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: reference
        ]
    }

    /// Returns nil if the item doesn't exist; throws on any other failure (e.g. access refused).
    private static func read(_ item: [String: Any]) throws -> Data? {
        var query = item
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw KeychainError.unknown(status) }
        return data
    }
}
