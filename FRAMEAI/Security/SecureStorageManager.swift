import Foundation
import CryptoKit
import Security

/// At-rest encryption for local image files (Phase 6).
///
/// - AES-GCM (CryptoKit) with a 256-bit key generated once and stored in the
///   iOS Keychain (kSecClassGenericPassword, accessible only when unlocked,
///   this device only).
/// - Encrypted files carry a magic prefix so `load` can transparently handle
///   both new encrypted files and legacy plaintext files written before
///   Phase 6 (backward-compatible read; new writes are always encrypted).
/// - Files are written with FileProtectionType.complete.
enum SecureStorageManager {
    private static let magic = Data("FRAMEAI-ENC-v1:".utf8)
    private static let keyAccount = "frameAI.storageKey"
    private static let service = "FRAMEAI"

    enum SecureStorageError: Error {
        case keyUnavailable
        case decryptionFailed
    }

    // MARK: - Key management

    private static var cachedKey: SymmetricKey?

    /// Returns the storage key, creating and persisting it on first use.
    static func storageKey() throws -> SymmetricKey {
        if let cachedKey { return cachedKey }
        if let stored = KeychainStore.read(service: service, account: keyAccount),
           let data = Data(base64Encoded: stored), data.count == 32 {
            let key = SymmetricKey(data: data)
            cachedKey = key
            return key
        }
        let key = SymmetricKey(size: .bits256)
        let raw = key.withUnsafeBytes { Data($0) }
        KeychainStore.write(raw.base64EncodedString(), service: service, account: keyAccount)
        cachedKey = key
        return key
    }

    /// Destroys the storage key. After this, every encrypted file in the app
    /// sandbox is permanently unreadable — used only by full account erasure.
    static func destroyKey() {
        cachedKey = nil
        KeychainStore.delete(service: service, account: keyAccount)
    }

    static var hasKey: Bool { KeychainStore.read(service: service, account: keyAccount) != nil }

    // MARK: - Encrypt / decrypt data

    static func encrypt(_ data: Data) throws -> Data {
        let key = try storageKey()
        let sealed = try AES.GCM.seal(data, using: key)
        guard let combined = sealed.combined else { throw SecureStorageError.keyUnavailable }
        return magic + combined
    }

    static func isEncrypted(_ data: Data) -> Bool {
        data.starts(with: magic)
    }

    /// Decrypts data written by `encrypt`. Plaintext (legacy) data is returned
    /// unchanged so pre-Phase-6 photos keep loading.
    static func decrypt(_ data: Data) throws -> Data {
        guard isEncrypted(data) else { return data }
        let key = try storageKey()
        let box = try AES.GCM.SealedBox(combined: data.dropFirst(magic.count))
        return try AES.GCM.open(box, using: key)
    }

    // MARK: - File helpers

    /// Writes image data encrypted, with complete file protection.
    static func writeEncrypted(_ data: Data, to url: URL) throws {
        let encrypted = try encrypt(data)
        try encrypted.write(to: url, options: [.atomic, .completeFileProtection])
    }

    /// Reads a file and returns decrypted data (legacy plaintext passes through).
    static func readDecrypted(from url: URL) throws -> Data {
        try decrypt(Data(contentsOf: url))
    }

    /// Securely removes a file (best-effort overwrite is not meaningful on
    /// flash/APFS; removal + key destruction is the effective guarantee).
    static func secureDelete(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
}

/// HTTPS + consent gateway for ALL outbound traffic (Phase 6).
/// Every cloud sync / cloud AI request must pass through `validate` first:
/// non-HTTPS URLs and missing consent throw before any byte is sent.
enum NetworkGateway {
    enum GatewayError: Error, LocalizedError {
        case notHTTPS
        case consentMissing(String)
        var errorDescription: String? {
            switch self {
            case .notHTTPS: return "HTTPSでないURLへの送信はブロックされました"
            case .consentMissing(let kind): return "「\(kind)」の同意がOFFのため送信をブロックしました"
            }
        }
    }

    static func validate(url: URL, consentGranted: Bool, consentName: String) throws {
        guard url.scheme?.lowercased() == "https" else { throw GatewayError.notHTTPS }
        guard consentGranted else { throw GatewayError.consentMissing(consentName) }
    }
}
