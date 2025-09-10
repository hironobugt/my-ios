# Glaiceon iOS App (Xcode版)

このプロジェクトは、xtoolからXcodeに移行されたSwiftUIアプリです。

## セットアップ

1. **Xcodeでプロジェクトを開く**
   ```bash
   open Glaiceon.xcodeproj
   ```

2. **開発チームIDの設定**
   - Xcodeでプロジェクトを開いた後、プロジェクトナビゲーターでプロジェクト名をクリック
   - "Signing & Capabilities"タブを選択
   - "Team"ドロップダウンから適切な開発チームを選択

3. **Bundle Identifierの変更**
   - 必要に応じて`com.example.Glaiceon`を独自のBundle Identifierに変更

4. **設定ファイルの更新**
   - `Configuration.plist`内のAPIエンドポイントとStripeキーを実際の値に更新

## プロジェクト構造

```
Glaiceon/
├── GlaiceonApp.swift          # メインアプリエントリーポイント
├── ContentView.swift          # ルートビュー
├── Views/                     # すべてのSwiftUIビュー
│   ├── LoginView.swift
│   ├── MainView.swift
│   ├── ConfirmationView.swift
│   ├── RegisterView.swift
│   ├── ForgotPasswordView.swift
│   ├── BillingView.swift
│   ├── PaymentViews.swift
│   ├── StripePaymentViews.swift
│   ├── UploadViews.swift
│   ├── FilePickers.swift
│   └── Components/
│       └── ThumbnailView.swift
├── Models/                    # データモデル
│   ├── User.swift
│   ├── Upload.swift
│   ├── ArchiveItem.swift
│   └── Billing.swift
├── Services/                  # ビジネスロジック
│   ├── AuthService.swift
│   ├── APIService.swift
│   ├── UploadService.swift
│   ├── BillingService.swift
│   ├── ArchiveService.swift
│   ├── ConfigurationManager.swift
│   ├── KeychainService.swift
│   └── FileMonitorService.swift
├── Configuration.plist        # アプリ設定
└── Assets.xcassets           # アプリアイコンとアセット
```

## 依存関係

- **Stripe iOS SDK**: 決済処理用
  - StripePaymentSheet
  - StripePayments

## ビルドと実行

1. Xcodeでプロジェクトを開く
2. シミュレーターまたは実機を選択
3. ⌘+R でビルド・実行

## 注意事項

- iOS 17.0以上が必要
- 実機でテストする場合は、有効なApple Developer Programメンバーシップが必要
- Stripe決済機能を使用する場合は、適切なStripeキーの設定が必要

## xtoolからの主な変更点

- Swift Package ManagerからXcodeプロジェクトファイル(.xcodeproj)に移行
- プロジェクト構造をXcode標準に合わせて調整
- ビルド設定とターゲット設定をXcode形式で定義
- アセットカタログの追加