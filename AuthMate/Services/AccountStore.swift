import Foundation
import Combine
import SwiftUI

@MainActor
class AccountStore: ObservableObject {
    @Published var accounts: [OTPAccount] = []
    private let defaultsKey = "AuthMateAccounts"
    
    init() {
        loadAccounts()
        KeychainManager.registerLegacyReferences(accounts.map(\.secretReference))
    }
    
    private func loadAccounts() {
        if let data = UserDefaults.standard.data(forKey: defaultsKey) {
            if let decoded = try? JSONDecoder().decode([OTPAccount].self, from: data) {
                accounts = decoded.sorted(by: Self.sortComparator)
                // First launch after colours became persistent: assign them once and save
                if assignMissingColors() { saveAccounts() }
                return
            }
        }
        accounts = []
    }
    
    /// Gives a colour to every account that doesn't have a valid one yet, then keeps it forever
    /// (colours are persisted, so adding/removing accounts never recolours the others).
    /// Each new colour is the least used so far, skipping the colours of the neighbouring
    /// tiles; ties go to palette order. Returns true if anything changed.
    @discardableResult
    private func assignMissingColors() -> Bool {
        let count = CardColorModel.pastelColors.count
        let isValid = { (i: Int) in i >= 0 && i < count }
        var usage = [Int](repeating: 0, count: count)
        for account in accounts where isValid(account.colorIndex) {
            usage[account.colorIndex] += 1
        }

        var changed = false
        for i in accounts.indices where !isValid(accounts[i].colorIndex) {
            var neighbours = Set<Int>()
            // Two columns: i ± 1 sits beside (or diagonally), i ± 2 above and below
            for j in [i - 2, i - 1, i + 1, i + 2] where accounts.indices.contains(j) {
                neighbours.insert(accounts[j].colorIndex)
            }

            let candidates = (0..<count).filter { !neighbours.contains($0) }
            let pool = candidates.isEmpty ? Array(0..<count) : candidates
            let best = pool.min { usage[$0] != usage[$1] ? usage[$0] < usage[$1] : $0 < $1 }!

            accounts[i].colorIndex = best
            usage[best] += 1
            changed = true
        }
        return changed
    }

    nonisolated private static func sortComparator(_ a: OTPAccount, _ b: OTPAccount) -> Bool {
        let aKey = (a.issuer?.lowercased() ?? a.name.lowercased())
        let bKey = (b.issuer?.lowercased() ?? b.name.lowercased())
        if aKey != bKey { return aKey < bKey }
        return a.name.lowercased() < b.name.lowercased()
    }
    
    private func saveAccounts() {
        if let encoded = try? JSONEncoder().encode(accounts) {
            UserDefaults.standard.set(encoded, forKey: defaultsKey)
        }
    }
    
    func addAccount(name: String, issuer: String?, secret: String) throws {
        // Validate secret by trying to decode it
        _ = try Base32Decoder.decode(base32String: secret)
        
        let account = OTPAccount(id: UUID(), name: name, issuer: issuer)
        try KeychainManager.saveSecret(secret.replacingOccurrences(of: " ", with: "").uppercased(), for: account.secretReference)
        
        accounts.append(account)
        accounts.sort(by: Self.sortComparator)
        assignMissingColors()
        saveAccounts()
    }
    
    func parseURI(_ uriString: String) throws {
        guard let url = URLComponents(string: uriString) else {
            throw NSError(domain: "Invalid URI", code: 1, userInfo: [NSLocalizedDescriptionKey: String(localized: "Malformed URL format")])
        }
        
        if url.scheme == "otpauth-migration" {
            let accountsRaw = try GoogleAuthMigrationDecoder.decode(uri: uriString)
            guard !accountsRaw.isEmpty else {
                throw NSError(domain: "Empty Migration", code: 3, userInfo: [NSLocalizedDescriptionKey: String(localized: "No accounts found in export")])
            }
            
            for dto in accountsRaw {
                do {
                    try addAccount(name: dto.name, issuer: dto.issuer.isEmpty ? nil : dto.issuer, secret: dto.secret)
                } catch {
                    print("Error importing \(dto.name): \(error)")
                    // Skip invalid entries
                }
            }
            return
        }
        
        guard url.scheme == "otpauth", url.host == "totp" else {
            throw NSError(domain: "Invalid URI", code: 1, userInfo: [NSLocalizedDescriptionKey: String(localized: "Invalid URI format. Only otpauth:// or otpauth-migration:// are supported")])
        }
        
        var name = url.path.replacingOccurrences(of: "^/", with: "", options: .regularExpression)
        var issuer: String? = nil
        var secret = ""

        if let issuerRanges = name.range(of: ":") {
            issuer = String(name[..<issuerRanges.lowerBound])
            name = String(name[issuerRanges.upperBound...]).trimmingCharacters(in: .whitespaces)
        }
        if name.isEmpty { name = "Account" }
        
        url.queryItems?.forEach { item in
            if item.name.lowercased() == "secret", let value = item.value {
                secret = value
            } else if item.name.lowercased() == "issuer", let value = item.value {
                issuer = value
            }
        }

        let algorithm = url.queryItems?.first(where: { $0.name.lowercased() == "algorithm" })?.value?.uppercased() ?? "SHA1"
        let digits    = url.queryItems?.first(where: { $0.name.lowercased() == "digits"    })?.value ?? "6"
        let period    = url.queryItems?.first(where: { $0.name.lowercased() == "period"    })?.value ?? "30"
        guard algorithm == "SHA1", digits == "6", period == "30" else {
            throw NSError(domain: "Unsupported URI", code: 4, userInfo: [NSLocalizedDescriptionKey: String(localized: "This URI uses TOTP parameters (algorithm, digits, or period) that AuthMate does not yet support")])
        }

        guard !secret.isEmpty else {
            throw NSError(domain: "Missing Secret", code: 2, userInfo: [NSLocalizedDescriptionKey: String(localized: "Secret is missing")])
        }
        
        try addAccount(name: name, issuer: issuer, secret: secret)
    }
    
    func delete(at offsets: IndexSet) {
        for index in offsets {
            let account = accounts[index]
            KeychainManager.deleteSecret(for: account.secretReference)
        }
        accounts.remove(atOffsets: offsets)
        saveAccounts()
    }
    

}
