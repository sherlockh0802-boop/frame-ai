# FRAME AI — Xcode セットアップ＆実機ビルド手順書（最短手順）

対象：Xcode 15 以降（Swift 5.9+）、iOS 17.0+、iPhone 実機。

## 1. 新規プロジェクト作成（約3分）
1. Xcode → Create New Project → iOS → **App**
2. Product Name：`FRAMEAI` ／ Interface：**SwiftUI** ／ Language：**Swift** ／ Storage：**SwiftData**
3. 保存先はどこでもよい（この一式の `frame-ai` フォルダとは別で構わない）

## 2. 生成ファイルの整理
1. プロジェクトナビゲータで、自動生成された以下を削除（ゴミ箱へ）：
   - `ContentView.swift`、`Item.swift`（生成されたサンプルモデル）
   - 自動生成の `FRAMEAIApp.swift` は**この一式の同名ファイルで置き換える**
2. Finder からこの一式の `FRAMEAI/` フォルダ内の **.swift 全62ファイル** を
   プロジェクトへドラッグ＆ドロップ → 「Copy items if needed」にチェック → Add
   - フォルダごとドラッグしてもよい（グループとして追加される）
3. テスト：新しい Unit Testing Bundle が無ければ File → New → Target → Unit Testing Bundle
   （名前 `FRAMEAITests`）を追加し、`FRAMEAITests/` の .swift 7ファイルをテストターゲットへ追加

## 3. Info.plist 設定（必須・忘れると実機で即クラッシュ）
Target → Info → Custom iOS Target Properties に2キーを追加（文言は同梱 `FRAMEAI/Info.plist` と同じ）：
- `Privacy - Camera Usage Description`：
  「顔写真を撮影して、メガネの試着プレビューと顔分析に使用します。写真は端末内にのみ保存され、外部に送信されることはありません。」
- `Privacy - Photo Library Usage Description`：
  「顔写真を選んで、メガネの試着プレビューと顔分析に使用します。写真は端末内にのみ保存され、外部に送信されることはありません。」

## 4. ビルド設定の確認
- Deployment Target：**iOS 17.0**
- Swift Language Version：**Swift 5**（5.9+）
- 署名：Signing & Capabilities で自分の Apple ID チームを選択（実機実行に必須）

## 5. 実機ビルド確認
1. iPhone を接続し、実行先に実機を選択
2. Run（⌘R）。初回は iPhone 側で「デベロッパモード」有効化と証明書の信頼が必要
3. 確認ポイント（受け入れチェック）：
   - Welcome → ゲスト開始 → 印象を最大3つ選択 → 5タブが表示される
   - Style Gallery に8種テンプレートが出る（初回起動で自動シード）
   - 顔写真を取り込むと端末内分析が走り、簡易/詳細が表示される
   - Gallery のカードから Studio が開き、7部位編集・Undo/Redo が効く
   - Studio の「AI診断」→ 診断画面、「改善案」→ Before/After
   - Gallery の「AI STYLIST の提案（6案）」→ 6案・再生成・履歴
   - Compare に各画面から追加でき、ピン留め＋右スワイプ切替＋同期ズームが効く
   - My Collection でカテゴリー作成・複製・削除ができる
   - Settings で同期の確認ダイアログ、データ管理・削除が開く
4. テスト：⌘U で FRAMEAITests（全Phase分）を実行

## 6. エラーが出たら
- エラー一覧（ファイル名とメッセージ）をそのまま Muse へ渡してください。
  静的監査で潰し切れなかった API 差異は、実エラーを基にピンポイントで修正します。
- よくある初回エラー：Info.plist キー不足（実行時クラッシュ）、
  テストターゲットにアプリ本体がリンクされていない（`@testable import FRAMEAI` の失敗）
  → テストターゲットの Host Application 設定を確認。

## フォルダ構成（Xcode グループ構成に対応）
```
FRAMEAI/
├── FRAMEAIApp.swift            … エントリポイント（Schema：全8モデル）
├── Info.plist                  … 使用許諾文言（要：ターゲットInfoへ転記）
├── Design/Theme.swift
├── Models/                     … SwiftDataモデル＋列挙型＋検証
├── Data/EyewearSeedData.swift  … 初期8テンプレート
├── Services/                   … 顔分析・写真保存・AI STYLIST・同意
├── Rendering/                  … TryOnRenderingProtocol / Bezier / SceneKit / テクスチャ
├── Scoring/                    … 診断計算・6案生成エンジン
├── Editing/                    … スナップショット・Undo/Redo・プリセット
├── Comparison/                 … 比較管理・同期ビューア
├── Collection/                 … カテゴリー管理・複製/削除
├── Security/                   … AES-GCM暗号化・通信ゲートウェイ
├── Sync/                       … クラウド同期・アカウント移行
├── Extensions/UIColor+Hex.swift
└── Views/                      … 全画面（Welcome〜Settings）
FRAMEAITests/                   … Phase 1〜6 テスト
```
