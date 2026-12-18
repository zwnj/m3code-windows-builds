# M3 Code Windows x64 個人配布ビルダー

非公式のビルド専用リポジトリ。M3 Code 本体のフォークは不要。毎日 JST 03:17 頃に上流 main を確認し、未配布のコミットのみ Windows Server 2022 でビルドする。ビルド時に `patches/strata-bridge.patch` を適用し、Strata-friend用のCloudflare Accessプロキシと生成速度Bridgeを組み込む。Windows 側は JST に限らず端末ローカル時刻 09:00 に更新を確認し、ダイアログで承認してからダウンロード、バックアップ、通常の NSIS インストールを行う。Tailscale / Docker / WSL / Android Studio は不要。

[![Build status](https://github.com/zwnj/m3code-windows-builds/actions/workflows/build-windows.yml/badge.svg)](https://github.com/zwnj/m3code-windows-builds/actions/workflows/build-windows.yml) · [最新配布](https://github.com/zwnj/m3code-windows-builds/releases/latest) · [上流 main](https://github.com/MiaAI-Lab/m3code/commits/main/)

追従状況は Actions の最新実行の Summary を参照。上流バージョン、コミット、最新配布タグ、ビルド要否と理由を毎回記録する。上流コミットかビルダーが変わった場合にビルドする。成功バッジは追従そのものを保証しない。

## 1. GitHub に登録

自分の GitHub に `m3code-windows-builds` などの公開リポジトリを作成する（空のリポジトリを推奨）。ZIP を展開し、この README と同じ階層で PowerShell を開く。

```powershell
git init -b main
git add .
git commit -m "Add personal Windows build pipeline"
git remote add origin https://github.com/YOUR_NAME/m3code-windows-builds.git
git push -u origin main
```

YOUR_NAME を自分の名前に置換。GitHub Actions の実行を許可し、Actions → Build M3 Code Windows x64 → Run workflow を実行する。認証情報やローカルの `.m3code` は絶対にコミットしない。公開リポジトリの標準 runner は通常無料、private は課金枠を確認。定期実行は遅延・停止される場合がある。

初回はログを確認し、Releases に `M3-Code-Setup.exe`, `build-info.json`, `SHA256SUMS.txt`, `UPSTREAM-LICENSE.txt` があることを確認。アプリ本体のバージョンは上流の `apps/desktop/package.json` から取得する。Release 名には上流バージョンと短縮コミット SHA を表示する。既存 updater との互換性のため manifest の `version` は `1.0.<run_number>` のままとし、実際のアプリバージョンは `upstreamVersion`、更新順序は `sequence`、元のソースは `commit` で追跡する。インストーラーの固定ファイル名も維持する。上流コミットとビルダーが同じ配布タグの再実行はスキップする。ワークフローの名前や履歴をリセットする場合は単調増加性を維持すること。

## 2. Windows 更新クライアント

既存の開発版を終了し、バックグラウンドサービス・エージェントも停止する。既存のデータ保存先を必ず確認する。既定値は `$env:USERPROFILE\.t3` だが、以前の環境で `.m3code` や別のパスを使用していた場合は `-DataHome` でそのパスを明示する。誤ったパスを指定すると既存の履歴が表示されない。`$env:T3CODE_HOME` が設定済みの場合も確認する。既存の公式 T3 Code と共存させないこと（上流の App ID を維持しており、インストーラーが競合する可能性がある）。初回は手動で重要プロジェクトもバックアップする。

展開したファイルを自分で確認し、ダウンロード由来のブロックがある場合のみ `Unblock-File .\scripts\Install-Updater.ps1, .\scripts\Update.ps1` を実行。PowerShell 5.1 で以下を実行する。

```powershell
.\scripts\Install-Updater.ps1 -Repository YOUR_NAME/m3code-windows-builds
```

別データフォルダがあれば `-DataHome 'D:\m3data'`、追加バックアップ対象は `-ExtraBackupPaths @('D:\other-m3-data')`、時刻変更は `-DailyTime '10:00'`。登録は現在のユーザーのタスクのみ、SYSTEM や管理者実行は不要。環境変数 T3CODE_HOME と T3CODE_DISABLE_AUTO_UPDATE をユーザー単位で設定するので、サインアウト・再ログインしてから利用する。他の T3 インストールにも影響し得るため共存には別の起動環境が必要。

初回インストールおよび手動更新確認:

```powershell
& "$env:LOCALAPPDATA\M3CodePersonalUpdater\Update.ps1" -Manual
```

ダイアログのリリース情報を確認し、必要ならブラウザで Releases とコミット差分を確認してから Yes を押す。ダウンロード後に SHA-256 とサイズを照合、終了状態を確認、バックアップを作成し、通常のインストーラーを起動する。無人インストールしない。インストーラー完了を自分で確認してから成功を記録する。拒否した場合は翌日再通知。PC が停止中やログアウト中は通知されず、ログイン後の実行はタスクスケジューラに依存する。

本体の Electron updater は無効。自分の Releases だけを使う外部 updater を選んだ理由は、未署名 Electron 更新のバージョン差、承認・バックアップ挿入、配布元切替の安全性。タスクが毎日通知するのでアプリを常時起動する必要はない。追加常駐プロセスはない。

手動更新では利用可能な `curl.exe` でインストーラーを取得し、進捗を表示する。バックアップは8スレッドでコピーする。現行配布は毎回インストーラー全体（今回のビルドでは約215 MB）を取得する。上流のNSISビルドはblockmapを生成するが、この外部 updater はまだ差分適用に対応していないため、blockmapだけを公開してもダウンロード量は減らない。

## 3. バックアップと復旧

`%LOCALAPPDATA%\M3CodePersonalUpdater\backups` に、指定したデータフォルダのスナップショットと `paths.json` を保存。自動削除なし。機密情報を含む可能性があるためクラウド同期や共有は禁止、BitLocker 等を推奨。アプリとサービスを完全に止めること。プロセス検出は補助で、全ての DB writer を判別できる保証はない。リンク先や別マシンのデータ、外部 worktree、Git リポジトリ、Codex/Google の認証ストアは完全バックアップの対象外。必要なら個別に安全に保存する。

復旧: 旧版のインストーラーを Releases から取得し、現行アプリとサービスを終了。現行データを別名で退避し、選んだバックアップの `paths.json` に従いデータを元の場所へコピーして旧版を導入する。上書きマージは避ける。`installed.json` は最後に成功した配布番号なので、ロールバック後も新しい版への再通知を希望する場合のみ旧バックアップの状態に戻す。復旧の動作は未検証。

## 4. プライバシーと配布の安全性

`privacy_check.py` は apps/packages/native の実装ファイルにある既知のテレメトリー URL・SDK 初期化などを検査し、未レビューの一致があれば配布を停止する。初回から誤検出する可能性あり。ログの finding ID を確認し、実際に送信しないコードと確認できた行だけ `config/privacy-allowlist.json` に `"ID": "レビュー理由"` を追加する。安易に一括許可しない。静的検査は難読化、依存ライブラリ、動的 URL、未知の送信先、バイナリの挙動を保証しない。実機ネットワーク監査を推奨。プロバイダーへのプロンプト通信は通常どおり行われる。

ビルドには書込権限を渡さず、別 job で Release を公開する。認証トークンをチェックアウトに永続化しない。ただし上流コードを CI で実行し成果物を信頼する設計で、悪意ある変更を完全には防げない。Actions は現状タグ参照（導入後に検証したフル SHA に固定推奨）。GitHub の 2FA、ブランチ保護、必要に応じて publish job の Environment 承認を推奨。チェックサムは同じ配布元から取得するため真正性の独立した証明ではない。インストーラーは未署名、SmartScreen 等の警告を自動回避しない。公開前に上流のライセンスとブランド表示を確認。

## 5. T3 Code への将来移行

`config/upstream.json` と `patches/` に上流依存部分を分離。ただし T3 への自動切替は意図的に拒否する。M3 の開発終了時は、T3 のソースをレビューし、テレメトリー除去パッチと検査を作成、アプリ ID/NSIS/データ形式/認証/Android 互換性をテストする。別ディレクトリ・別配布チャンネルで試し、バックアップ後に移行する。現在の更新クライアントも M3 の manifest のみ受理するので、切替時は明示的に変更が必要。Git と AGENTS.md はそのまま利用可能。会話・認証・E2EE・ローカルモデル設定は保証しない。

## 6. 停止・トラブルシュート

` .\scripts\Remove-Updater.ps1` でタスクだけ解除。設定・バックアップ・環境変数は保持。GitHub 側は Actions → workflow → Disable workflow。runner の Spectre ライブラリ不足、ソースのパッチアンカー変更、依存関係の変更で失敗した場合、チェックを無効化せずログに従い修正する。Windows 上の実ビルド、インストール、Android の接続は未検証。Android APK は上流 Releases から別途取得し、LAN 接続可否を確認する（VPN や Tailscale は本構成に含まない）。

## 参照

- https://github.com/MiaAI-Lab/m3code/blob/main/scripts/build-desktop-artifact.ts
- https://github.com/MiaAI-Lab/m3code/blob/main/docs/user/network-calls.md
- https://github.com/voidzero-dev/setup-vp
- https://www.electron.build/docs/features/auto-update/
- https://www.electron.build/docs/features/security/
