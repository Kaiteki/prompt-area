# Claude Code 引き継ぎ文書

## アプリの概要

macOS メニューバー常駐の、すりガラス風フローティングテキストエディタ。
AI ツールにプロンプトを貼る前の「一時置き場」として使う。
Swift / SwiftUI + AppKit（NSPanel）で実装。macOS 14+ 対象。

---

## アーキテクチャ

### 全体の流れ

```
prompt_areaApp（@main）
  └─ MenuBarExtra + 設定メニュー
  └─ AppDelegate（NSApplicationDelegateAdaptor）
       └─ FloatingPanel（NSPanel サブクラス）
            └─ NSHostingView
                 └─ ContentView（SwiftUI）
                      └─ PromptTextView（NSViewRepresentable）
                           └─ PromptNSTextView（NSTextView サブクラス）
```

### 各ファイルの責務

#### `prompt_areaApp.swift`
- `MenuBarExtra` でメニューバーアイコンと設定メニューを提供
- `@AppStorage` で設定値を読み書き（`bgOpacity`, `darkMode`, `autoPaste`, `hotkeyPreset`）
- `setOpacity(_:)` → `AppDelegate.applyOpacity(_:)` を呼ぶ

#### `AppDelegate.swift`
- `FloatingPanel`（`NSPanel` サブクラス）の生成・表示・非表示
- Carbon API でグローバルホットキー登録（`RegisterEventHotKey`）
- ホットキー押下 → `togglePanel()` → `showPanel()` / `hidePanel()`
- `showPanel()`: 前のアプリを記録、フェードイン、テキスト全選択
- `hidePanel()`: フェードアウト、前のアプリに戻る、必要なら自動ペースト
- 自動ペースト: `AXIsProcessTrusted()` 確認後 `CGEvent` で ⌘V を送出
- ウィンドウ位置・サイズを `UserDefaults`（`panelFrame`）に永続化

#### `ContentView.swift`
- メイン UI（ZStack: すりガラス背景 + ドラッグハンドル + テキストエリア + フッター）
- スロット管理: `slotTextsData`（JSON `[String]`）に3スロット分を保存
- 履歴管理: `historyData`（JSON `[String]`）に最大50件
- `historyIndex`: -1 = 現在の入力, 0〜 = 何件前の履歴
- `savedDraft`: 履歴閲覧中に元のテキストを退避
- `showingHistoryList`: ⌘J の履歴一覧オーバーレイの表示フラグ
- フッター: 文字数 / 語数（タップで切替）/ 履歴ナビ中の表示 / コピー完了フィードバック

#### `PromptTextView.swift`
- `NSTextView` を `NSViewRepresentable` でラップ
- コールバック: `onEscape`, `onCopyAndClose`, `onHistoryPrev`, `onHistoryNext`, `onUserTyped`, `onSlotChange`, `onHistoryList`
- `hidePlaceholder: Bool` — 履歴一覧表示中はプレースホルダーとテキストを非表示（`scrollView.alphaValue = 0`）
- `PromptNSTextView.draw()`: テキストが空のときショートカット一覧を描画
- フォントサイズ変更は `onFontSizeChange` コールバック経由

---

## AppStorage キー一覧

| キー | 型 | 用途 |
|---|---|---|
| `fontSize` | Double | テキストのフォントサイズ（デフォルト17） |
| `historyData` | Data | 履歴（JSON `[String]`、最大50件） |
| `showWordCount` | Bool | フッターを語数表示にするか |
| `autoPaste` | Bool | コピー後に自動ペーストするか |
| `currentSlot` | Int | 現在のスロット番号（0/1/2） |
| `slotTextsData` | Data | 3スロット分のテキスト（JSON `[String]`） |
| `bgOpacity` | Double | ウィンドウの不透明度（1.0/0.97/0.86） |
| `darkMode` | Bool | ダークモード |
| `hotkeyPreset` | String | グローバルホットキー設定 |
| `panelFrame` | String | ウィンドウ位置・サイズ（`NSStringFromRect`） |
| `promptText` | String | 旧バージョンからの移行用（スロット0の初回読み込み時のみ参照） |

---

## 設計上の判断（いじるときの注意）

### なぜ `NSTextView` を使っているか
SwiftUI の `TextEditor` はキーボードショートカットの細かい制御ができない（⌘Return, ⌘↑↓ 等）。`NSTextView` サブクラスで `keyDown` をオーバーライドして対応。

### 履歴一覧（⌘J）に `NSTableView` を使っている理由
SwiftUI の `List` + `onKeyPress` は矢印キーをカーソル移動として消費してしまい、項目選択として使えない。`NSTableView` は矢印キーによる選択をネイティブにサポート。

### すりガラス効果
`NSVisualEffectView`（material: `.sidebar`, blendingMode: `.behindWindow`, state: `.active`）。
ウィンドウの透過度は `panel.alphaValue` で制御（`isOpaque = false`, `backgroundColor = .clear` 固定）。

### 履歴一覧表示中のテキスト非表示
`scrollView.alphaValue = 0` でスクロールビュー全体を隠す。SwiftUI 側の `HistoryListView` は別レイヤーなので影響なし。`PromptNSTextView.hidePlaceholder` フラグでプレースホルダー描画もスキップ。

### ドラッグハンドル
`NSTrackingArea` + `mouseEntered`/`mouseExited` でカーソルを `openHand` に変更。`mouseDownCanMoveWindow = true` でドラッグ移動を許可。

---

## 既知の制限・将来の改善候補

- シートごとに独立した履歴を持たせる（現在は全シート共通50件）
- ウィンドウサイズのデフォルト値が固定（640×480）
- アクセシビリティ（VoiceOver）未対応
- ⌘J 履歴一覧から削除・編集はできない

---

## ビルド・開発フロー

```bash
# リポジトリをクローン
git clone https://github.com/Kaiteki/prompt-area.git
cd prompt-area

# Xcode で開く
open prompt_area.xcodeproj
```

Xcode で署名チームを自分のものに変更して Run。
`PRODUCT_BUNDLE_IDENTIFIER = "qumori.prompt-area"` は必要に応じて変更。
