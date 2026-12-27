//
//  FeedDiscovery.swift
//  向井聡のRSSリーダー
//
//  Created by 向井聡 on 2026/12/23.
//

import Foundation

struct DiscoveredFeed {
    let title: String
    let feedURL: String
}

enum DiscoveryError: Error {
    case notFound
}

func discoverFeed(from urlString: String) async throws -> DiscoveredFeed {
    var string = urlString.trimmingCharacters(in: .whitespaces)
    if !string.hasPrefix("http") { string = "https://" + string }
    guard let url = URL(string: string) else { throw DiscoveryError.notFound }

    let (data, response) = try await URLSession.shared.data(from: url)
    let html = String(data: data, encoding: .utf8)
        ?? String(data: data, encoding: .shiftJIS) ?? ""

    // すでにRSSのURLだった場合
    if html.contains("<rss") || html.contains("<feed") || html.contains("<rdf:RDF") {
        return DiscoveredFeed(title: extractTitle(from: html) ?? "", feedURL: string)
    }

    // HTMLの中の <link rel="alternate" ...> を探す
    for tag in matches(of: "<link[^>]*>", in: html) {
        let lower = tag.lowercased()
        guard lower.contains("alternate"),
              lower.contains("rss") || lower.contains("atom") || lower.contains("rdf"),
              let href = attribute("href", in: tag) else { continue }

        let feedURL = URL(string: href, relativeTo: response.url ?? url)?.absoluteString ?? href
        return DiscoveredFeed(title: extractTitle(from: html) ?? "", feedURL: feedURL)
    }

    // 見つからなければ、よくある場所を試す
    for path in ["/feed", "/rss", "/index.rdf", "/atom.xml", "/feed.xml"] {
        guard let candidate = URL(string: path, relativeTo: url)?.absoluteURL else { continue }
        if let (data, _) = try? await URLSession.shared.data(from: candidate) {
            let text = String(data: data, encoding: .utf8) ?? ""
            if text.contains("<rss") || text.contains("<feed") || text.contains("<rdf:RDF") {
                return DiscoveredFeed(title: extractTitle(from: text) ?? "",
                                      feedURL: candidate.absoluteString)
            }
        }
    }

    throw DiscoveryError.notFound
}

private func matches(of pattern: String, in text: String) -> [String] {
    guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return [] }
    let range = NSRange(text.startIndex..., in: text)
    return regex.matches(in: text, range: range).compactMap {
        Range($0.range, in: text).map { String(text[$0]) }
    }
}

private func attribute(_ name: String, in tag: String) -> String? {
    let pattern = "\(name)\\s*=\\s*[\"']([^\"']+)[\"']"
    guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
          let match = regex.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag)),
          let range = Range(match.range(at: 1), in: tag) else { return nil }
    return String(tag[range])
}

private func extractTitle(from text: String) -> String? {
    guard let regex = try? NSRegularExpression(pattern: "<title[^>]*>(.*?)</title>",
                                               options: [.caseInsensitive, .dotMatchesLineSeparators]),
          let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
          let range = Range(match.range(at: 1), in: text) else { return nil }
    var title = String(text[range])
    title = title.replacingOccurrences(of: "<![CDATA[", with: "")
                 .replacingOccurrences(of: "]]>", with: "")
    return title.trimmingCharacters(in: .whitespacesAndNewlines)
}
