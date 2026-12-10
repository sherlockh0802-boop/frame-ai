import Foundation
import Observation

/// Opt-in cloud sync (Phase 6). Default OFF. The manager works against an
/// abstract provider so the app is fully functional with no backend at all:
/// the bundled `LocalOnlySyncProvider` performs no network I/O and simply
/// reports that sync is not configured, keeping everything local and safe.
/// A CloudKit provider can be dropped in later without UI changes.
protocol CloudSyncProvider {
    var name: String { get }
    func upload(payload: Data, kind: SyncDataKind) async throws
    func deleteAllCloudData() async throws
}

/// Placeholder provider: no network access whatsoever.
struct LocalOnlySyncProvider: CloudSyncProvider {
    let name = "未設定（ローカルのみ）"
    enum ProviderError: Error { case notConfigured }
    func upload(payload: Data, kind: SyncDataKind) async throws { throw ProviderError.notConfigured }
    func deleteAllCloudData() async throws { throw ProviderError.notConfigured }
}

enum SyncDataKind: String, CaseIterable, Identifiable {
    case collection = "お気に入りデザイン・コレクション"
    case historyAndSettings = "診断履歴・設定"
    case facePhotos = "顔写真データ"
    var id: String { rawValue }
}

/// Per-kind opt-ins, stored in UserDefaults. Face photos default OFF and the
/// UI labels them as such, per the brief's recommendation.
enum SyncPreferences {
    private static func key(_ kind: SyncDataKind) -> String { "frameAI.sync.\(kind)" }
    static func isEnabled(_ kind: SyncDataKind) -> Bool {
        UserDefaults.standard.bool(forKey: key(kind))  // default false for every kind
    }
    static func set(_ kind: SyncDataKind, enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: key(kind))
    }
    static var syncPaused: Bool {
        get { UserDefaults.standard.bool(forKey: "frameAI.sync.paused") }
        set { UserDefaults.standard.set(newValue, forKey: "frameAI.sync.paused") }
    }
}

@MainActor
@Observable
final class CloudSyncManager {
    enum Status: Equatable {
        case off
        case paused
        case ready(providerName: String)
        case syncing
        case failed(String)
    }

    private(set) var status: Status = .off
    private(set) var lastSyncAt: Date?
    let provider: CloudSyncProvider

    init(provider: CloudSyncProvider = LocalOnlySyncProvider()) {
        self.provider = provider
    }

    func refreshStatus(consentGranted: Bool) {
        if !consentGranted { status = .off }
        else if SyncPreferences.syncPaused { status = .paused }
        else { status = .ready(providerName: provider.name) }
    }

    /// Uploads one payload for one kind. The Phase 6 gateway runs FIRST:
    /// consent OFF (or paused, or the kind not selected) throws before the
    /// provider is touched, so nothing can leak out by accident.
    func sync(payload: Data, kind: SyncDataKind, consentGranted: Bool) async throws {
        guard consentGranted else {
            throw NetworkGateway.GatewayError.consentMissing("クラウド同期")
        }
        guard !SyncPreferences.syncPaused else {
            throw NetworkGateway.GatewayError.consentMissing("クラウド同期（一時停止中）")
        }
        guard SyncPreferences.isEnabled(kind) else {
            throw NetworkGateway.GatewayError.consentMissing("同期項目「\(kind.rawValue)」")
        }
        status = .syncing
        do {
            try await provider.upload(payload: payload, kind: kind)
            lastSyncAt = .now
            refreshStatus(consentGranted: consentGranted)
        } catch {
            status = .failed(error.localizedDescription)
            throw error
        }
    }

    /// Deletes cloud-side data only. Local data is never touched here —
    /// turning sync off or wiping the cloud must not delete anything on the
    /// device (hard requirement of the brief).
    func deleteCloudDataOnly(consentGranted: Bool) async throws {
        guard consentGranted else { throw NetworkGateway.GatewayError.consentMissing("クラウド同期") }
        try await provider.deleteAllCloudData()
    }
}
