# FRAME AI 静的監査レポート（Xcode 初回ビルド前 / Phase 1〜6 全62ファイル）

検証方法：全 Swift ファイルの横断 grep・モデル定義と全呼び出し側の突き合わせ・括弧バランス検査・型の重複検査・import 検査。
この VM には Swift ツールチェーンが無いためコンパイル実行はしていない。以下は静的に確定できる不整合のみを挙げ、修正済み。

## 発見して修正した不整合（重大順）

### 1. FaceModels+Phase2.swift の括弧構造の破損
`extension FaceAnalysis` が `mergedRatioData` の直後で閉じられており、`phase2Ratios` と `metrics` が
ファイルスコープに漏れ出していた（トップレベルに computed var は置けず、末尾に余分な `}` もあった）。
→ 2つのプロパティを extension 内に戻して修正。

### 2. CollectionCategoryStore.swift の import 欠落
`CollectionOperations` が `ModelContext`（SwiftData）を使うのに `import Foundation` のみだった
（Phase 5 作業時に追加した import が消えていた）。→ `import SwiftData` を追加。

### 3. MainTabView.swift の import 欠落
同ファイル内の `RootView` が `@Query` を使うのに `import SwiftUI` のみだった。→ `import SwiftData` を追加。

### 4. CloudSyncManager.swift の import 欠落
`@Observable` マクロを使うのに `import Observation` がなかった。→ 追加。
併せて UI から状態を書き換えるマネージャとして `@MainActor` を付与し、
Phase6Tests 側の生成を `await` に修正（Swift 6 の厳格並行性でも通る形）。

### 5. Phase2Tests / Phase3Tests の import 欠落
`UIGraphicsImageRenderer` / `UIColor` を使うのに `import XCTest` のみだった。→ `import UIKit` を追加。

### 6. UIImage / UIColor を直接使う View 群に import UIKit を明示
SwiftUI は UIKit を再エクスポートするため多くの環境では通るが、明示が安全。
対象：FaceAnalysisDetailView / SynchronizedComparisonImageView / MyCollectionView /
CollectionDetailSheet / DataManagementView / CompareStudioView / AIRecommendationListView / TryOnStudioView。

### 7. SettingsPrivacyView の二重の同期トグル
Phase 1 の素朴な `Toggle("クラウド同期")` が残っており、Phase 6 の確認ダイアログ付き
専用セクションと二重管理になっていた（ダイアログを経ずに ON にできてしまう）。
→ Phase 1 トグルを撤去し、専用セクションへ一本化。
併せてクラウドAIの説明文が「顔写真が送信されます」と誤記していた（実装は比率のみ送信）ため、
実態に合わせて修正。

### 8. TryOnStudioView の未使用状態
Phase 4 で実リンクに置き換えた後も残っていた `showDiagnosisHandoff` /
`diagnosisDesignName`（未使用）を削除。

## 検査して問題がなかった項目
- モデル登録：FRAMEAIApp の Schema に全8モデル（UserProfile / FacePhotoSet / FaceAnalysis /
EyewearDesign / AIRecommendation / CollectionItem / ComparisonSet / ConsentRecord）が登録済み。
- @Model 制約：永続化プロパティは全て基本型・Data・[UUID] のみ。CGPoint や部位パラメータは
Codable→Data 変換経由（FaceMetrics は非永続の値型、部位は JSON Data）で問題なし。
- プロパティ突き合わせ：全ファイルの `design.*`（27種）・部位サブプロパティ（22種）・
`item.*` / `rec.*` / `profile.*` アクセスをモデル定義と照合し、全て実在を確認。
- TryOnRenderingProtocol：Bezier / SceneKit（アダプタ含む）のシグネチャ完全一致を確認。
- 型の重複定義なし。括弧バランスは全ファイル正常（修正後）。
- 主要 API のシグネチャ照合：DiagnosisScoreCalculator.calculate / evaluate / selectAIPick、
AIRecommendationEngine.generate / generateAll / recordBatch / batches、
LocalStylistEngine.commentary / improvements、ImprovementApplier.apply、
DesignHistoryManager.checkpoint / undo / redo、EyewearSeedData.seedIfNeeded / templates、
OnDeviceFaceAnalyzer.analyze / combineScores、SceneKitTryOnEngine.metalnessRoughness、
ProceduralTextureGenerator.texture — 呼び出し側と一致。

## 残る不確実性（静的監査の限界）
- SceneKit / Vision / SwiftData の一部 API は実コンパイルでしか確定できない
（例：`ModelContext.delete(model:)` の throws 有無 — 現コードは `try?` でどちらでも通る形にしてある）。
- SwiftData の `@Model` クラスを `@State` で保持する箇所（Studio / Improvement）は
Swift 5.9 では動作するが、Swift 6 言語モードでは警告になり得る。
- 本レポートは「静的に確定できるエラー」を潰したものであり、ビルド成功の保証ではない。
Xcode での初回ビルド結果が出たら、そのエラー一覧を持ってきてもらえれば残りを潰せる。
