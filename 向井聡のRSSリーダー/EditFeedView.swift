//
//  EditFeedView.swift
//  向井聡のRSSリーダー
//
//  Created by 向井聡 on 2026/12/23.
//

import SwiftUI
import SwiftData

struct EditFeedView: View {
    let feed: Feed
    let categories: [Category]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var urlString: String
    @State private var selectedCategory: Category?
    @State private var clearArticles = false   // ← (1) ここに追加
    
    @Query private var allFeeds: [Feed]

    private var duplicateTitle: Bool {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return false }
        return allFeeds.contains {
            $0.persistentModelID != feed.persistentModelID &&
            $0.title.trimmingCharacters(in: .whitespaces)
                .localizedCaseInsensitiveCompare(trimmed) == .orderedSame
        }
    }
    
    init(feed: Feed, categories: [Category]) {
        self.feed = feed
        self.categories = categories
        _title = State(initialValue: feed.title)
        _urlString = State(initialValue: feed.urlString)
        _selectedCategory = State(initialValue: feed.category)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("ブログを編集").font(.headline)

            TextField("タイトル", text: $title)
                .textFieldStyle(.roundedBorder)
            TextField("RSSのURL", text: $urlString)
                .textFieldStyle(.roundedBorder)

            Picker("カテゴリー", selection: $selectedCategory) {
                Text("なし").tag(Category?.none)
                ForEach(categories) { category in
                    Text(category.name).tag(Category?.some(category))
                }
            }

            Toggle("既存の記事を削除する", isOn: $clearArticles)  // ← (2) ここに追加
                .disabled(feed.urlString == urlString)

            HStack {
                Spacer()
                Button("キャンセル") { dismiss() }
                Button("保存") {
                    let urlChanged = feed.urlString != urlString
                    if clearArticles {                              // ← (3) ここに追加
                        for article in feed.articles {
                            context.delete(article)
                        }
                    }
                    feed.title = title
                    feed.urlString = urlString
                    feed.category = selectedCategory
                    dismiss()
                    if urlChanged {
                        Task { await refresh(feed: feed, context: context) }
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(title.isEmpty || urlString.isEmpty || duplicateTitle)
            }
        }
        .padding()
        .frame(width: 360)
    }
}
