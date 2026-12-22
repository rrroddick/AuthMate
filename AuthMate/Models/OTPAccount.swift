import Foundation

struct OTPAccount: Identifiable, Codable {
    var id: UUID
    var name: String
    var issuer: String?
    
    // Palette index, persisted so an account keeps its colour forever.
    // -1 = not assigned yet (accounts saved by older versions): AccountStore assigns it once.
    var colorIndex: Int = -1
    
    // Custom reference to the secret stored in the Keychain.
    // The secret is never stored in UserDefaults.
    var secretReference: String {
        return "TOTP-Secret-\(id.uuidString)"
    }
    
    private enum CodingKeys: String, CodingKey {
        case id, name, issuer, colorIndex
    }
}

// In an extension so the memberwise initializer stays available
extension OTPAccount {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        issuer = try c.decodeIfPresent(String.self, forKey: .issuer)
        // Missing in data saved before colours were persisted
        colorIndex = try c.decodeIfPresent(Int.self, forKey: .colorIndex) ?? -1
    }
}
