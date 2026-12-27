//
//  Models.swift
//  向井聡のRSSリーダー
//
//  Created by 向井聡 on 2026/12/22.
//

import SwiftData
import Foundation

@Model
final class Category {
    var name: String
    @Relationship(deleteRule: .cascade, inverse: \Feed.category)
    var feeds: [Feed] = []
    init(name: String) { self.name = name }
}

@Model
final class Feed { // 登録ブログ
    var title: String
    var urlString: String // RSSのURL
    var category: Category?
    @Relationship(deleteRule: .cascade, inverse: \Article.feed)
    var articles: [Article] = []
    init(title: String, urlString: String, category: Category? = nil) {
        self.title = title
        self.urlString = urlString
        self.category = category
    }
}

@Model
final class Article {
    var title: String
    var link: String
    var summary: String
    var content: String = "" // ← 追加
    var publishedAt: Date
    var isReadLater: Bool = false // (2) Read later用
    var isRead: Bool = false
    var readAt: Date? = nil   // ← 追加
    var feed: Feed?
    init(title: String, link: String, summary: String, publishedAt: Date, feed: Feed? = nil) {
        self.title = title
        self.link = link
        self.summary = summary
        self.publishedAt = publishedAt
        self.feed = feed
    }
}
