import XCTest
import CryptoKit
@testable import FRAMEAI

final class Phase6Tests: XCTestCase {

    // MARK: Encryption round-trip and legacy plaintext passthrough
    func testEncryptionRoundTrip() throws {
        let original = Data("face-photo-bytes".utf8)
        let encrypted = try SecureStorageManager.encrypt(original)
        XCTAssertTrue(SecureStorageManager.isEncrypted(encrypted))
        XCTAssertNotEqual(encrypted, original)
        XCTAssertEqual(try SecureStorageManager.decrypt(encrypted), original)
        // Legacy (pre-Phase-6) plaintext passes through unchanged
        XCTAssertFalse(SecureStorageManager.isEncrypted(original))
        XCTAssertEqual(try SecureStorageManager.decrypt(original), original)
    }

    func testKeyPersistsAcrossCalls() throws {
        let a = try SecureStorageManager.storageKey()
        let b = try SecureStorageManager.storageKey()
        XCTAssertEqual(a.withUnsafeBytes { Data($0) }, b.withUnsafeBytes { Data($0) })
    }

    // MARK: Network gateway: HTTPS + consent are hard gates
    func testGatewayBlocksHTTPAndMissingConsent() {
        let https = URL(string: "https://example.com/sync")!
        let http = URL(string: "http://example.com/sync")!
        XCTAssertThrowsError(try NetworkGateway.validate(url: http, consentGranted: true, consentName: "同期"))
        XCTAssertThrowsError(try NetworkGateway.validate(url: https, consentGranted: false, consentName: "同期"))
        XCTAssertNoThrow(try NetworkGateway.validate(url: https, consentGranted: true, consentName: "同期"))
    }

    // MARK: Sync preferences default OFF (face photos included)
    func testSyncDefaultsOff() {
        for kind in SyncDataKind.allCases {
            let key = "frameAI.sync.\(kind)"
            UserDefaults.standard.removeObject(forKey: key)
            XCTAssertFalse(SyncPreferences.isEnabled(kind), "\(kind) must default OFF")
        }
    }

    // MARK: Sync manager refuses to touch the provider without consent
    func testSyncBlockedWithoutConsent() async {
        final class SpyProvider: CloudSyncProvider {
            var name = "spy"
            var uploads = 0
            func upload(payload: Data, kind: SyncDataKind) async throws { uploads += 1 }
            func deleteAllCloudData() async throws {}
        }
        let spy = SpyProvider()
        let manager = await CloudSyncManager(provider: spy)  // manager is @MainActor-isolated
        do {
            try await manager.sync(payload: Data(), kind: .collection, consentGranted: false)
            XCTFail("must throw without consent")
        } catch {
            XCTAssertEqual(spy.uploads, 0)
        }
        // Kind not individually selected also blocks, even with global consent
        SyncPreferences.set(.collection, enabled: false)
        do {
            try await manager.sync(payload: Data(), kind: .collection, consentGranted: true)
            XCTFail("must throw when the kind is not selected")
        } catch {
            XCTAssertEqual(spy.uploads, 0)
        }
    }

    // MARK: Migration verification: counts must match, guest only
    func testMigrationVerify() {
        let counts = DataCounts(profiles: 1, photoSets: 2, analyses: 2, designs: 9,
                                recommendations: 6, collectionItems: 3, consentRecords: 4)
        XCTAssertNoThrow(try AccountMigrationService.verify(before: counts, after: counts, wasGuest: true))
        var changed = counts
        changed.designs += 1
        XCTAssertThrowsError(try AccountMigrationService.verify(before: counts, after: changed, wasGuest: true))
        XCTAssertThrowsError(try AccountMigrationService.verify(before: counts, after: counts, wasGuest: false))
    }
}
