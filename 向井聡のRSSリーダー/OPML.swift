//
//  OPML.swift
//  向井聡のRSSリーダー
//
//  Created by 向井聡 on 2026/12/27.
//

import Foundation
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static var opml: UTType {
        UTType(filenameExtension: "opml") ?? .xml
    }
}

struct OPMLFeedEntry {
    let title: String
    let urlString: String
    let categoryName: String?
}

struct OPMLImportData {
    let entries: [OPMLFeedEntry]
    let categoryNames: [String]
}

enum OPMLService {
    static func parse(data: Data) -> OPMLImportData {
        let delegate = OPMLParserDelegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        _ = parser.parse()
        return OPMLImportData(
            entries: delegate.entries,
            categoryNames: delegate.categoryNames
        )
    }

    static func makeOPML(categories: [Category], uncategorizedFeeds: [Feed]) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"

        var lines: [String] = [
            #"<?xml version="1.0" encoding="UTF-8"?>"#,
            #"<opml version="2.0">"#,
            "  <head>",
            "    <title>向井聡の 【entity-RSS¦canonical_name=RSS】 リーダー</title>",
            "    <dateCreated>\(formatter.string(from: Date()))</dateCreated>",
            "  </head>",
            "  <body>"
        ]

        for category in categories.sorted(by: {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }) {
            let name = escapeAttribute(category.name)
            lines.append(#"    <outline text="\#(name)" title="\#(name)">"#)
            for feed in category.feeds.sorted(by: {
                $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }) {
                lines.append(feedOutline(feed, indent: "      "))
            }
            lines.append("    </outline>")
        }

        for feed in uncategorizedFeeds.sorted(by: {
            $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }) {
            lines.append(feedOutline(feed, indent: "    "))
        }

        lines.append("  </body>")
        lines.append("</opml>")
        return lines.joined(separator: "\n") + "\n"
    }

    private static func feedOutline(_ feed: Feed, indent: String) -> String {
        let title = escapeAttribute(feed.title)
        let url = escapeAttribute(feed.urlString)
        return #"#(indent)<outline type="rss" text="\#(title)" title="\#(title)" xmlUrl="\#(url)"/>"#
    }

    private static func escapeAttribute(_ string: String) -> String {
        string
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}

private final class OPMLParserDelegate: NSObject, XMLParserDelegate {
    private(set) var entries: [OPMLFeedEntry] = []
    private(set) var categoryNames: [String] = []

    private var elementStack: [String] = []
    private var categoryStack: [String?] = []

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let element = elementName.lowercased()

        if element == "outline" {
            let name = (attributeDict["text"] ?? attributeDict["title"] ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let xmlURL = attributeDict["xmlUrl"]
                ?? attributeDict["xmlURL"]
                ?? attributeDict["xmlurl"]

            if let xmlURL,
               !xmlURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let urlString = xmlURL.trimmingCharacters(in: .whitespacesAndNewlines)
                entries.append(
                    OPMLFeedEntry(
                        title: name.isEmpty ? (URL(string: urlString)?.host ?? urlString) : name,
                        urlString: urlString,
                        categoryName: categoryStack.compactMap { $0 }.last
                    )
                )
                categoryStack.append(nil)
            } else {
                let ignoredNames: Set<String> = [
                    "subscriptions", "my subscriptions", "購読リスト"
                ]
                let isWrapper = ignoredNames.contains(name.lowercased())

                if elementStack.last == "body",
                   !name.isEmpty,
                   !isWrapper,
                   !categoryNames.contains(name) {
                    categoryNames.append(name)
                }
                categoryStack.append(name.isEmpty || isWrapper ? nil : name)
            }
        }

        elementStack.append(element)
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        if elementName.lowercased() == "outline", !categoryStack.isEmpty {
            categoryStack.removeLast()
        }
        if !elementStack.isEmpty {
            elementStack.removeLast()
        }
    }
}

struct OPMLDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.opml, .xml] }
    static var writableContentTypes: [UTType] { [.opml] }

    var text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        text = String(decoding: data, as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
