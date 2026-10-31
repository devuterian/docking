<div align="center">

<img src="assets/icon.svg" width="180" alt="Docking アイコン" />

# Docking

### SD カードを挿すだけで NAS へのコピー、Google フォトへのアップロード、Lightroom への読み込みまで

[한국어](README.md) | [English](README.en.md) | **日本語**

</div>

カメラのカードを Mac に挿すと、メニューバーから小さなウインドウが出てきます。コピー先、Google フォトにアップロードするか、Lightroom Classic に読み込むかを選んで開始を押せば終わりです。同じカードをもう一度挿すと、処理済みのファイルは飛ばします。

もともと自分の作業用に作ったので、私の作業の流れに合わせてあります。それでも設定を変えれば他の人も使えるように整理しました。

## 機能

- カードを挿すと新しいファイルだけを選び、確認ウインドウを出すか、すぐに開始
- NAS や外付けドライブに撮影日ごと（`2026/2026-10-14`）にコピーし、xxHash でコピーを検証
- NAS がマウントされていなければ SMB アドレスで自動接続
- [gotohp](https://github.com/xob0t/gotohp) で Google フォトにアップロード（アルバム、Live Photos のペアリング、速度制限）
- コピーしたフォルダを Lightroom Classic に読み込み（同梱のプラグインを使用）
- 自宅かどうかを判定：近くの自宅 Wi-Fi 名、だめなら Tailscale で NAS にローカルアドレスでつながっているか
- 外出中はアップロードを後回しにするか写真だけアップロードし、ローカルドライブに保存したフォルダは帰宅後に NAS へ移動
- 移動するときは Lightroom カタログのフォルダ位置も書き換えるので、現像設定、レーティング、キーワードもそのまま
- コピーとアップロードが確認できたカードは空にする（確認済みのカメラファイルだけ削除、または exFAT でフォーマット）
- DJI のように USB でつなぐカメラも認識
- 韓国語、英語

## 動作環境

- macOS 15 以降
- Google フォトへのアップロード：[gotohp](https://github.com/xob0t/gotohp) アプリがインストールされ、アカウントにログインしていること
- Lightroom への読み込み：Lightroom Classic
- Tailscale は任意です。Wi-Fi 名が読めないとき（有線接続など）だけ使います

## ビルド

[XcodeGen](https://github.com/yonaskolb/XcodeGen) と Xcode が必要です。

```sh
brew install xcodegen
./scripts/build.sh            # build/Docking.app
./scripts/build.sh --install  # /Applications/Docking.app にも入れる
```

デフォルトはアドホック署名（`-`）です。アドホック署名だと、macOS がビルドのたびに別のアプリとみなし、リムーバブルボリュームへのアクセス許可をまた求めてきます。署名証明書があれば、次のように渡してください。

```sh
DOCKING_SIGN_IDENTITY="Apple Development: 名前 (チームID)" ./scripts/build.sh --install
```

## 設定

初回起動時は、メニューバーのアイコンから設定を開いて、まず次を設定してください。

- **コピー**：3 つのコピー先（NAS とドライブ 2 つ）のフォルダを選び、NAS のアドレス（`smb://user@nas.local/photo`）を入力します。アドレスを空にすると NAS は自動接続しません。
- **ネットワーク**：自宅の Wi-Fi 名をカンマ区切りで入力します。Wi-Fi 名を読むには位置情報の許可が必要です。
- **Google フォト**：gotohp でログイン済みのアカウントから、アップロード先を選びます。
- **Lightroom**：オンにすると、プラグインを `~/Library/Application Support/Adobe/Lightroom/Modules` に自動でインストールします。

## 注意事項

- **SD カードの名前を容量に変更します。** 256GB のカードは `256GB`、1TB のカードは `1TB` になります。カードスロットに挿したカードだけが対象で、USB でつないだカメラはそのままです。
- **カードを空にするときにフォーマットを選ぶと、カード全体が消去されます。** コピー先に同じファイルが今あるかを確認し直してからでないと実行できませんが、`DCIM` などのカメラフォルダ以外にあるファイルも一緒に消えるので、画面に出る一覧を必ず確認してください。カメラファイルだけ削除する方は、ほかのファイルを残します。
- Lightroom カタログの位置を書き換えるのは、Lightroom が終了しているときだけです。書き換える前に、カタログの隣の `Docking Backups` フォルダにバックアップを作ります（最新 3 つを保持）。

## ライセンス

[MIT](LICENSE)
