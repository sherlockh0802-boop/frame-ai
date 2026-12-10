import Foundation
import AuthenticationServices
import SwiftUI

/// Guest -> account linking (Phase 6).
///
/// Losslessness argument: guest data in this app is keyed by nothing — the
/// SwiftData records (photos, analyses, designs, collection, recommendations,
/// consent history) carry no user-id foreign keys. "Migration" therefore does
/// not copy or rewrite a single record; it only flips UserProfile.isGuest to
/// false and stores the account identifier. Because nothing is moved, nothing
/// can be dropped or overwritten. A pre-migration snapshot of record counts
/// is taken and verified after the flip, and the operation aborts (leaving
/// the profile untouched) if the counts differ.
struct DataCounts: Equatable {
    var profiles: Int
    var photoSets: Int
    var analyses: Int
    var designs: Int
    var recommendations: Int
    var collectionItems: Int
    var consentRecords: Int
}

enum AccountMigrationService {
    enum MigrationError: Error, LocalizedError {
        case alreadyLinked
        case countMismatch
        case signInCancelled
        var errorDescription: String? {
            switch self {
            case .alreadyLinked: return "すでにアカウント連携済みです"
            case .countMismatch: return "移行前後でデータ件数が一致しなかったため、中断しました（データは変更されていません）"
            case .signInCancelled: return "サインインがキャンセルされました"
            }
        }
    }

    /// The pure core of the migration: given the profile state and the counts
    /// before/after, decide whether linking may commit. Unit-tested.
    static func verify(before: DataCounts, after: DataCounts, wasGuest: Bool) throws {
        guard wasGuest else { throw MigrationError.alreadyLinked }
        guard before == after else { throw MigrationError.countMismatch }
    }

    /// Stores the Apple user identifier on the profile. Kept separate from
    /// the SwiftData write so the view layer owns the transaction.
    static func applyLink(profile: UserProfile, appleUserId: String) {
        profile.isGuest = false
        profile.accountId = appleUserId
    }
}

/// Sign in with Apple button wrapper. On success it returns the stable
/// Apple user identifier; the caller then runs the count-verified link.
struct SignInWithAppleView: View {
    var onSuccess: (String) -> Void
    var onFailure: (Error) -> Void

    var body: some View {
        SignInWithAppleButton(.signIn) { request in
            request.requestedScopes = []  // the app needs no name/email; identifier only
        } onCompletion: { result in
            switch result {
            case .success(let authorization):
                if let credential = authorization.credential as? ASAuthorizationAppleIDCredential {
                    onSuccess(credential.user)
                }
            case .failure(let error):
                onFailure(error)
            }
        }
        .signInWithAppleButtonStyle(.black)
        .frame(height: 48)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
