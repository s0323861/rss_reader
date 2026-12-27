# 📰 向井聡の RSS リーダー

Feedly風の、macOS向けRSSリーダーです。  
SwiftUIとSwiftDataで作った、自分用の小さなアプリです。

![スクリーンショット](screenshot.jpg)

## ✨ 主な機能

- 📚 ブログの登録・編集・削除
- 🔎 ブログのURLからRSSを自動で探す
- 🗂️ カテゴリーの追加・名前変更・削除
- ☀️ Today / All / Read later / 最近読んだ
- 🔢 カテゴリーやブログごとの未読件数表示
- 🖼️ faviconと記事サムネイルの表示
- 📖 RSS本文の表示と、元の記事へのリンク
- ✅ 既読・未読の切り替え、すべて既読
- 🔖 Read laterへの保存
- 🔍 タイトル・概要・本文・ブログ名の検索
- 📥📤 OPMLのインポート・エクスポート
- 🔄 アプリ起動時の自動更新

## 🛠️ 使っているもの

- Swift
- SwiftUI
- SwiftData
- XMLParser
- WKWebView

## 🚀 使い方

1. 左上の「＋」からブログを登録します。ブログのトップページURLでも、RSSのURLでも大丈夫です。
2. フォルダーのボタンからカテゴリーを追加できます。
3. 上下矢印のメニューから、OPMLのインポート・エクスポートができます。
4. 右上の検索欄から記事を検索できます。

Feedlyなどから移行する場合は、OPMLファイルをインポートすると、カテゴリーとブログをまとめて登録できます。

## 💻 ビルド方法

```bash
git clone https://github.com/s0323861/rss_reader.git
cd rss_reader
```

Xcodeで `.xcodeproj` ファイルを開いて実行してください。

必要に応じて、Signing & Capabilitiesで次の設定を確認してください。

- Outgoing Connections (Client)
- User Selected File: Read/Write

httpのRSSを読む場合は、Info.plistで `Allow Arbitrary Loads` を有効にする必要があります。

## 📝 メモ

- 記事本文の表示内容は、RSSに含まれている内容によって変わります。
- OPMLには、ブログとカテゴリーの情報だけが含まれます。既読状態やRead laterは含まれません。
- 個人利用を想定して作っています。

## 📄 ライセンス

MIT Licenseです。詳しくは [LICENSE](LICENSE) をご覧ください。
