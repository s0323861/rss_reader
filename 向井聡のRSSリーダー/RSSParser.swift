//
//  RSSParser.swift
//  向井聡のRSSリーダー
//
//  Created by 向井聡 on 2026/12/22.
//

import Foundation
import SwiftData

@MainActor
func refresh(feed: Feed, context: ModelContext) async {
    print("ATS設定:", Bundle.main.infoDictionary?["NSAppTransportSecurity"] ?? "なし")
    print("取得開始:", feed.urlString)
    guard let url = URL(string: feed.urlString) else {
        print("URLが不正です")
        return
    }
    do {
        let (data, response) = try await URLSession.shared.data(from: url)
        if let http = response as? HTTPURLResponse {
            print("ステータス:", http.statusCode, "サイズ:", data.count)
        }
        let items = RSSParser().parse(data: data)
        print("パースできた記事数:", items.count)
        if let first = items.first {
            print("1件目:", first.title, first.link)
        }
        var existingByLink: [String: Article] = [:]
        for article in feed.articles where existingByLink[article.link] == nil {
            existingByLink[article.link] = article
        }
        for item in items {
            if let existing = feed.articles.first(where: { $0.link == item.link }) {
                existing.publishedAt = parseDate(item.pubDate)
                existing.content = item.content // ← 追加
                existing.summary = item.description
            } else {
                let article = Article(title: item.title, link: item.link,
                                      summary: item.description,
                                      publishedAt: parseDate(item.pubDate), feed: feed)
                article.content = item.content // ← 追加
                context.insert(article)
                existingByLink[item.link] = article
            }
        }
        try? context.save()
    } catch {
        print("取得エラー:", error)
    }
}

// この下に前回の RSSParser クラスを貼る
final class RSSParser: NSObject, XMLParserDelegate {
    struct Item { var title = "", link = "", description = "", content = "", pubDate = "" }
    private var items: [Item] = []
    private var current: Item?
    private var text = ""

    func parse(data: Data) -> [Item] {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()
        return items
    }
    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String : String] = [:]) {
        text = ""
        if elementName == "item" || elementName == "entry" { current = Item() }
        if elementName == "link", let href = attributeDict["href"] { current?.link = href } // Atom用
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch elementName {
        case "title": current?.title = value
        case "link": if current?.link.isEmpty == true { current?.link = value }
        case "description", "summary": current?.description = value
        case "content:encoded", "content": current?.content = value
        case "pubDate", "updated", "published", "dc:date": current?.pubDate = value
        case "item", "entry": if let current { items.append(current) }; current = nil
        default: break
        }
    }
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if let string = String(data: CDATABlock, encoding: .utf8) {
            text += string
        }
    }
}

func parseDate(_ string: String) -> Date {
    // RSS 1.0 / Atom: 2026-12-22T10:30:00+09:00
    let iso = ISO8601DateFormatter()
    if let date = iso.date(from: string) { return date }

    // RSS 2.0: Tue, 22 Dec 2026 10:30:00 +0900
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    for format in ["EEE, dd MMM yyyy HH:mm:ss Z",
                   "EEE, dd MMM yyyy HH:mm:ss zzz"] {
        formatter.dateFormat = format
        if let date = formatter.date(from: string) { return date }
    }
    return Date()
}
