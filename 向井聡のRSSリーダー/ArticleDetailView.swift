//
//  ArticleDetailView.swift
//  向井聡のRSSリーダー
//
//  Created by 向井聡 on 2026/12/22.
//

import SwiftUI
import SwiftData
import WebKit

struct ArticleDetailView: View {
    let article: Article

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(article.feed?.title ?? "")
                    .font(.caption).foregroundStyle(.secondary)
                Text(article.title).font(.title2).bold()
                HStack {
                    Text(article.publishedAt, format: .dateTime.year().month().day())
                    Spacer()
                    Button {
                        article.isReadLater.toggle()
                    } label: {
                        Label(article.isReadLater ? "Read later済み" : "Read later",
                              systemImage: article.isReadLater ? "bookmark.fill" : "bookmark")
                    }
                    Button(article.isRead ? "未読にする" : "既読にする") {
                        article.setRead(!article.isRead)
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
                if let url = URL(string: article.link) {
                    Link("元の記事を開く", destination: url)
                        .onHover { inside in
                            if inside {
                                NSCursor.pointingHand.push()
                            } else {
                                NSCursor.pop()
                            }
                        }
                }
            }
            .padding()
            Divider()
            if let url = URL(string: article.link) {
                WebView(html: bodyHTML, baseURL: url)
            } else {
                Text("URLが不正です: \(article.link)").padding()
            }
        }

        .task(id: article.persistentModelID) {
            article.setRead(true)
        }
    }

    private var bodyHTML: String {
        let body = article.content.isEmpty ? article.summary : article.content
        return """
        <html><head><meta charset="utf-8">
        <style>
          body { font-family: -apple-system, sans-serif; font-size: 16px;
                 line-height: 1.8; margin: 24px; color: #222; }
          img { max-width: 100%; height: auto; }
          a { color: #06c; }
          @media (prefers-color-scheme: dark) {
            body { color: #ddd; background: #1e1e1e; }
            a { color: #6ab0ff; }
          }
        </style></head><body>\(body)</body></html>
        """
    }

}

struct WebView: NSViewRepresentable {
    let html: String
    let baseURL: URL?

    func makeNSView(context: Context) -> WKWebView { WKWebView() }

    func updateNSView(_ webView: WKWebView, context: Context) {
        guard context.coordinator.loadedHTML != html
                || context.coordinator.loadedBaseURL != baseURL else { return }
        context.coordinator.loadedHTML = html
        context.coordinator.loadedBaseURL = baseURL
        webView.loadHTMLString(html, baseURL: baseURL)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    class Coordinator {
        var loadedHTML: String?
        var loadedBaseURL: URL?
    }
}
