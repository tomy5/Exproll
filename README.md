<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="般若をモチーフにしたPrajñāのシンボル">
</p>

# Prajñā

*Born from anger. Built with wisdom.*

Prajñā（プラジュニャー）は、パスを貼り付けて目的の場所へ移動できるmacOS用ファイルビューアです。Windowsのエクスプローラーのように、アドレス欄からすぐにフォルダを開きたいという思いから生まれました。

## 使い方

**⌘L** でパス欄を選択し、パスを貼り付けて **Enter** を押します。
たとえば `~/Downloads` でダウンロードフォルダに、`..` でひとつ上の階層に移動します。絶対パス、相対パス、ローカルの `file://` URL に対応しています。

フォルダを1回クリックすると一覧が切り替わります。ファイルを1回クリックするか、ファイルのパスを直接入力すると、macOSで関連付けられたアプリが開きます。

| 操作 | キー・メニュー |
| --- | --- |
| パス欄を選択 | ⌘L |
| 戻る・進む | ⌘[ ・ ⌘] |
| 上の階層へ移動 | ⌘↑ |
| 一覧を更新 | ⌘R |
| 名前を変更 | ↑↓ で選択して F2、または右クリック →「名前の変更」 |
| パスをコピー | 右クリック →「パスをコピー」 |

名前の変更では、拡張子を除いた部分が選択されます。Enter で確定、Esc でキャンセルします。Macのキーボード設定によっては Fn + F2 を使います。

右上の検索欄で現在のフォルダ内を名前で絞り込めます。右下のチェックボックスで、隠しフォルダと隠しファイルの表示を個別に切り替えられます。

## ビルドと起動

macOS 14以降と、Swiftコンパイラを含む Xcode Command Line Tools が必要です。

```sh
git clone https://github.com/tomy5/prajna.git
cd prajna
./build.sh
open Prajna.app
```

ビルドしたMacのCPU向けに、ローカル署名付きの `Prajna.app` が生成されます。

## 開発

パスの解釈、一覧表示、名前変更、日時とファイルサイズの書式をテストするには、プロジェクトのルートで次のコマンドを実行します。

```sh
mkdir -p .build
swiftc Sources/Files.swift Tests/Check.swift -o .build/check
.build/check
```

アイコンを変更する場合は [Tools/Icon.swift](Tools/Icon.swift) を編集し、`swift Tools/Icon.swift` でアプリ用の `AppIcon.icns` と README 用の `docs/icon.png` を再生成してからビルドします。

## ライセンス

[Apache License 2.0](LICENSE)
