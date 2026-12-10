# FRAME AI — Phase 1（基盤構築）

iPhone向けパーソナル・アイウェアスタイリングアプリ「FRAME AI（仮称）」の Phase 1 実装。
Swift / SwiftUI / SwiftData、iOS 17.0以上、iPhone縦画面最適化。

## Xcode での始め方
1. Xcode で新規プロジェクトを作成: App / SwiftUI / Storage: SwiftData / iOS 17.0+
   - Product Name は `FRAMEAI` にすること（テストの `@testable import FRAMEAI` と一致させるため）
2. 自動生成された `FRAMEAIApp.swift` / `ContentView.swift` / `Item.swift` を削除
3. このリポジトリの `FRAMEAI/` フォルダ内のファイルをプロジェクトへ追加
4. `FRAMEAITests/MaterialFinishValidatorTests.swift` をテストターゲットへ追加
5. 実行すると Welcome 画面が表示される

注: この一式はソースファイルのセットです。`.xcodeproj` は含みません（生成方法は上記）。

## ファイル構成
```
frame-ai/
├── README.md
├── FRAMEAI/
│   ├── FRAMEAIApp.swift                  # @main / ModelContainer（cloudKitDatabase: .none = ローカル専用）
│   ├── Design/
│   │   └── Theme.swift                   # スタジオ風トーンの共通トークン
│   ├── Models/
│   │   ├── Enums.swift                   # BaseShape 8種 / RimType / RimThickness / Material / Finish / Pattern / DesiredImpression（最大3）
│   │   ├── PartParameters.swift          # 7部位それぞれの Codable パラメータ構造体
│   │   ├── UserProfile.swift             # 最大3件のバリデーション付き
│   │   ├── FaceModels.swift              # FacePhotoSet / FaceAnalysis（比率・ランドマークは JSON Data + 型付きペイロード）
│   │   ├── EyewearDesign.swift           # 7部位を JSON Data で独立保持、型付きアクセサ付き
│   │   ├── RecommendationAndCollection.swift  # AIRecommendation / CollectionItem
│   │   ├── ConsentRecord.swift           # 同意は1行=1状態（履歴方式）
│   │   └── MaterialFinishValidator.swift # 素材×仕上げの不適合バリデーション
│   ├── Services/
│   │   └── ConsentService.swift          # 初期全OFF生成 / 変更時の履歴追記
│   └── Views/
│       ├── WelcomeView.swift             # Welcome / Guest Start（Profile+初期同意を生成 → 印象選択へ）
│       ├── DesiredImpressionsView.swift  # 最大3つ・4つ目は明示的に制御＋理由表示
│       ├── MainTabView.swift             # RootView（未開始→Welcome、開始済→タブ）＋5タブ
│       ├── PlaceholderView.swift         # Phase 2〜5 のプレースホルダー（遷移確認用）
│       └── SettingsPrivacyView.swift     # Settings & Privacy（Phase 1で完全実装・同意履歴表示付き）
└── FRAMEAITests/
    └── MaterialFinishValidatorTests.swift # バリデーション / 上限3件 / 7部位の独立性のテスト
```

## 仕様に対する設計判断（要確認ポイント）
1. **同意履歴**: `ConsentRecord` は上書きせず、トグル変更ごとに新しい行を追加する方式にした。最新の行が現在の状態。履歴は Settings 画面で確認できる。
2. **7部位パラメータ**: 各部位を Codable 構造体にし、`EyewearDesign` には JSON Data として保持。部位ごとに型付きで読み書きでき、1部位の変更が他部位に影響しない（テストで検証）。将来の項目追加もスキーマ変更なしで吸収しやすい。
3. **素材×仕上げバリデーション**: 不適合リストを `MaterialFinishValidator` に明示。
   - ヘアライン（金属加工）× アセテート / TR90 / ウッド
   - グロス・ポリッシュ（非多孔質前提）× ウッド
   - アンティーク（金属メッキ／酸化）× アセテート / TR90 / ウッド
   - `combination` は金属パーツが仕上げを担えるため全仕上げを許可
   - `EyewearDesign.updateMaterialAndFinish` は不適合なら変更自体を拒否する
4. **クラウド完全OFF**: `ModelConfiguration(cloudKitDatabase: .none)` で、同意以前に同期基盤自体を無効化。同意ON時の同期有効化は Phase 2 以降の実装事項。
5. **顔データ**: `faceRatioData` / `landmarksData` は仕様通り Data（JSON）で保持し、`FaceRatioData` / `FaceLandmarksData` 型で安全にデコードできるようにした。

## Phase 1 の範囲外（プレースホルダー）
Style Gallery（Phase 2）/ Try-On Studio（Phase 3）/ Compare Studio・My Collection（Phase 5）は遷移確認用プレースホルダー。Undo/Redo・複数角度撮影もモデル側は拡張可能だが UI は未実装。

## 追加コードの取り込み（2026-12-10、ケンジ提示コード）
提示された2ファイルをそのままでは使わず、Phase 1モデルに合わせて修正して取り込んだ。
- `FRAMEAI/Models/FaceMetrics.swift`（新規）: 両コードが使うのに未定義だった型。座標系は「正規化・左上原点・y下向き（Vision由来なら y を反転）」、角度はラジアンと明記
- `FRAMEAI/Extensions/UIColor+Hex.swift`（新規）: 未定義だった `UIColor(hex:)`
- `FRAMEAI/Scoring/DiagnosisScoreCalculator.swift`: `design.frontPartWidthRatio` は存在しないプロパティだったため、`EyewearDesign+Derived.swift` で「公称フロント幅133mm＋frontPart.widthAdjustment mm」を顔幅比に換算する導出値として実装。あわせて halfRim のチェック先（baseShape→rimType）、印象タグ8種への拡張、ボーナス上限+25 を修正
- `FRAMEAI/Rendering/TryOnRenderEngine.swift`: `renderer.pointOfView` 未設定（カメラが使われない）、背景が不透明（合成で顔が隠れる）、eulerAngles の X に yaw を入れていた誤り、影ぼかしの extent 未クロップ、`colorHex.contains("clear")`（成立しない判定→アルファ判定へ）を修正。部位ビルダーは Phase 3 のスタブのまま（名前付き空ノード）で、現状 render() は実質ベース画像を返す

## Phase 2（2026-12-10 追加）
- `Services/LocalPhotoStore.swift`: 顔写真を Documents/FacePhotos に相対パスで保存・読込・削除。外部送信なし
- `Services/OnDeviceFaceAnalyzer.swift`: Vision（Landmarks + CaptureQuality）で端末内分析。比率は画素寸法で補正した相対値のみ（実寸mmは出さない）。品質/信頼度は純粋関数 `combineScores` に分離しテスト可能に。複数顔は最大の顔を採用、顔の角度・明るさを警告化
- `Models/FaceModels+Phase2.swift`: `FaceRatioDataPhase2` を Phase 1 の JSON Data にマージ保存（スキーマ移行なし）。`FaceAnalysis.metrics` でスコア計算・描画へ接続
- `Rendering/TryOnRenderingProtocol.swift`: 描画の抽象化。Phase 2 実装 `BezierTryOnRenderer`、Phase 3 用 `SceneKitTryOnRenderer` アダプタ併記
- `Rendering/BezierTryOnRenderer.swift`: PD×2.15 で自動フィット、Roll 回転、形状8種のベジェレンズ、リム種別（フル/ハーフ/アンダー/リムレス）・ブロウバーを近似表現。写真なし時はサンプルシルエット描画
- `Data/EyewearSeedData.swift`: 初期8テンプレート（名前の「（テンプレート）」接尾辞で識別、冪等シード、全テンプレートが素材×仕上げ検証を通ることをテスト）
- `Views/FaceSetupView.swift`: PhotosPicker + カメラ（UIImagePickerController ラッパー）、保存→分析→FacePhotoSet/FaceAnalysis 記録、複数セットをリスト管理（角度拡張対応）、削除は実ファイルと分析ごと
- `Views/FaceAnalysisDetailView.swift`: 簡易/詳細切替、信頼度0.6未満で警告バナー、詳細は比率数値＋ランドマーク重ね合わせ＋根拠、免責は両モードで常時表示
- `Views/StyleGalleryView.swift`: プレースホルダーを置換。顔ステータスヘッダー、形状/素材/お気に入り絞り込み、2列グリッド、ハート（= CollectionItem「お気に入り」で保存、スキーマ変更なし）、AI STYLIST スコアバッジ（分析がある場合）、詳細編集ボタンは Try-On Studio へ対象デザインIDを引き渡すシート（編集画面自体は Phase 3）
- Xcode 設定で追加が必要: Info に `NSCameraUsageDescription` と `NSPhotoLibraryUsageDescription`（カメラ撮影・写真選択の用途説明文）
- 既知の簡略化: フォックスのカットアイは左右対称（外側だけ持ち上げではない）、ハーフリムは弧の近似、テンプルの終端は耳位置ではなく画面端方向

## Phase 3（2026-12-10 追加）
- `Rendering/SceneKitTryOnEngine.swift`: 専用エンジン。7部位を実ジオメトリで構築（フロントは輪郭パスをストローク化して押し出し、ブリッジは弧＋キーホール、テンプルは奥行きボックス、ヨロイ＋装飾リベット、鼻パッド＋クリングスアーム、丁番はバレル数可変シリンダー、リム細部はインナーリム＋ミル打ちドット）。ハーフ/アンダーリムは弧のみ構築。旧 `TryOnRenderEngine`（スタブ版）は後方互換のため残置し、実描画は新エンジンへ移行
- `Rendering/ProceduralTextureGenerator.swift`: 柄6種のプロシージャルテクスチャ。シード付き決定的生成（同じデザイン→同じ画像、テストで検証）
- PBR: 素材7種×仕上げの metalness/roughness テーブル化。レンズは色7種・濃度・グラデーション（テクスチャ）・ミラー（reflective）を表現
- `Editing/DesignSnapshot.swift` / `DesignHistoryManager.swift`: 全項目の値スナップショットで Undo/Redo（最大30段、スライダーはドラッグ開始時に1回だけ記録）
- `Editing/DesignPresets.swift`: プリセット6種は「触る項目」だけを宣言し、未宣言の部位・項目は構造的に上書きしない（テストで検証）
- `Views/TryOnStudioView.swift`: 作業コピー方式（元のテンプレート/保存デザインを汚さない）。ピンチズーム＆パン、長押し比較（編集前）、9セクションのタブ式パネル、素材×仕上げの排他制御（不可の仕上げは理由注記つき、素材変更時は適合仕上げへ自動フォールバック＋注記）、定型色＋ColorPicker（#RRGGBBAA で保存）、レンズ免責文をパネル内に明記、保存は新規デザイン＋CollectionItem として登録、AI診断ボタンは Phase 4 接続ポイント
- Gallery の「詳細編集」と Try-On タブの両方から Studio を直接開くよう接続
- 注意: SceneKit の snapshot は実機/シミュレータ検証が必要（ヘッドレス環境では未検証）。テンプルは正面写真ではほぼ見えないため、形状確認は主に保存データとノード構造で行う前提

## Phase 4（2026-12-10 追加）
- `Scoring/DiagnosisScoreCalculator+Phase4.swift`: DiagnosisResult（4項目＋カテゴリ別根拠）、AI PICK 選定（総合→印象→調和の同点処理、低信頼度ラベル切替）
- `Scoring/AIRecommendationEngine.swift`: 候補プール64件（8形状×8バリエーション、全て素材×仕上げ検証通過）から方向別ランキングで 3方向×2案を生成。多様性キー（形状/リム構造/素材/色）の全体一意＋方向内形状一意を保証。再生成は rotation でバリエーションをずらす
- `RecommendationPersistence`: 再生成は挿入のみ（削除・変更なし）。過去セットは履歴として残り、お気に入り済みデザインは構造的に無傷。部分再生成後の表示セットは「最新バッチ＋不足方向を旧バッチで補完」で構成し、表示上の AI PICK はスコアから再計算して常に1つにする
- `Services/AIStylistService.swift`: 端末内ルールベース解説＋改善案（最大3件、ParameterChange として適用可能に構造化）。クラウドは同意ON時のみ・ペイロードは比率とデザインパラメータのみ（写真フィールド自体が存在しない）。失敗時は自動で端末内にフォールバック。APIキーは Keychain、エンドポイントは設定画面から。同意なしではクライアントが呼ばれないことをテストで検証
- `Views/DiagnosisDetailView.swift`: 総合点・4バースコア・Path描画の4軸レーダーチャート・根拠・必須免責文・低信頼度バナー
- `Views/AIRecommendationListView.swift`: 6案表示（SceneKit合成プレビュー、タグ、スコア、理由、AI PICK/参考おすすめバッジ、ハート、Studio/診断/改善案導線）、一括＆方向別再生成、履歴シート（再編集・改善案へ）
- `Views/ImprovementComparisonView.swift`: Before/After を同一条件で描画しスワイプ比較。適用は明示タップのみ、適用前に Undo スタックへ積み、適用後は Undo と再診断導線を表示
- Studio の「AI診断」ボタンは Phase 4 の診断画面＋改善案画面への実リンクに置き換え済み。Gallery ヘッダーからも提案一覧へ遷移可能

## Phase 5（2026-12-10 追加）
- 前提の訂正: `ComparisonSet` は Phase 1〜4 に存在しなかったため、新規 SwiftData エンティティとして追加（追加型の軽量移行）。`CollectionItem` にもスコア4項目+総合・解説・手動並び順を追加（全てデフォルト値あり＝軽量移行、未診断は 0 点ではなく「未診断」表示）
- `Comparison/ComparisonManager.swift`: 比較リスト（最大4・重複不可・ピン留め・削除時のピン繰り上げ・並べ替え）の純粋ロジック＋永続化。Gallery / 提案 / Collection / Studio の全画面に「比較に追加」を接続（Studio は作業コピーをデザインとして保存してから追加）
- `Comparison/SynchronizedComparisonImageView.swift`: 倍率・オフセットを単一の状態で両画像に適用する構造的同期（片方への操作が両方に即時連動）。全画面モーダルも同じ状態を共有
- `Views/CompareStudioView.swift`: 左=ピン留め（なければ先頭）固定、右=ページャーで切替。スペック表（形状/リム/素材/色・仕上げ/柄/レンズ＋総合・4項目スコア）、AI STYLIST 比較解説（端末内、差異・長所・希望印象との合致）、お気に入り（スコア付き保存）・Studio 再編集
- `Views/MyCollectionView.swift` / `CollectionDetailSheet.swift`: カテゴリーは UserDefaults の JSON で管理（初期：お気に入り/普段使い/仕事用/個性的、「お気に入り」はシステム用に改名・削除不可、削除時はアイテムを普段使いへ移動、改名はアイテムへ追随）。グリッド/リスト切替、保存順/スコア順/手動順（リストでドラッグ）。詳細シートでタイトル・メモ・カテゴリー編集、保存時スペック（7部位＋レンズ）とスコア・解説の閲覧、複製（デザイン＋画像ファイルを実コピー）、削除確認＋画像クリーンアップ（他アイテム参照時は残す）、Studio 再編集（7部位を完全復元）、比較へ送信
- Studio の保存は Phase 5 で完全保存に更新：試着画像＋保存時点のスコア4項目＋AI STYLIST 解説を CollectionItem に同時保存

## Phase 6（2026-12-10 追加・全Phase統合完了）
- `Security/SecureStorageManager.swift`: AES-GCM 暗号化（鍵は Keychain、端末内限定）。LocalPhotoStore の保存は全て暗号化＋completeFileProtection、読み込みはメモリ上でのみ復号。旧平文ファイルはマジックプレフィックス判別で互換読み取り。`NetworkGateway` が HTTPS＋同意を送信直前に検証
- `Sync/CloudSyncManager.swift`: CloudSyncProvider 抽象化（同梱は通信なしの LocalOnlySyncProvider＝実バックエンド未接続）。項目別オプトイン（全てデフォルトOFF、顔写真は推奨OFF表記）、一時停止、解除しても端末データ維持
- 設定画面の同期ONは「対象・目的・保存期間・解除可能性」の確認ダイアログを経てから ConsentRecord に記録する2段階フローに変更
- `Sync/AccountMigrationService.swift`: ゲスト→Sign in with Apple 連携。データにユーザーID外部キーが無いため移行は紐づけのみ（移動・複製なし＝欠損が構造的に起きない）。移行前後で全レコード件数を検証、不一致ならロールバック。UserProfile に accountId（デフォルト値あり）を追加
- `Views/DataManagementView.swift`: 顔写真の個別削除（ファイル＋分析）、クラウドデータのみ削除、全データ消去（全モデル＋ファイル＋鍵破棄、2段階確認）
- エッジケース補強：写真0枚時の Studio ガイドバナー、Compare の誘導を追加
- 自己検証レポートは `AppQualityChecklist.md`（未検証項目も明記）

## 最終統合（2026-12-10）
- タブ構成は Phase 1 確定の5タブ（Gallery / Try-On Studio / Compare Studio / My Collection / Settings & Privacy）を維持し、AI Diagnosis は独立タブにせず Gallery・Studio・提案画面からの遷移で接続する構成を、ケンジが最終統合指示書の代替案と比較した上で正式に選択・確定した（2026-12-10）。
- 初回起動ブートストラップ（同意初期レコード＋8種シード）を RootView に追加。描画は長辺1200px制限＋SceneKit は autoreleasepool 単位で解放。Info.plist（カメラ/写真の使用許諾文言）と XcodeSetupGuide.md を同梱。最終統合版は frame-ai-final.zip。
