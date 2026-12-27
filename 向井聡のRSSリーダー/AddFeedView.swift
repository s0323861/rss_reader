//
//  File.swift
//  向井聡のRSSリーダー
//
//  Created by 向井聡 on 2026/12/22.
//

import SwiftUI
import SwiftData

struct AddFeedView: View {
    let categories: [Category]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    
    @Query private var allFeeds: [Feed]
    
    @State private var title = ""
    @State private var urlString = ""
    @State private var selectedCategory: Category?
    @State private var isDiscovering = false
    @State private var discoveryFailed = false

    private var duplicateURL: Bool {
        allFeeds.contains { $0.urlString == urlString }
    }

    private var duplicateTitle: Bool {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return false }
        return allFeeds.contains {
            $0.title.trimmingCharacters(in: .whitespaces)
                .localizedCaseInsensitiveCompare(trimmed) == .orderedSame
        }
    }

    private var isDuplicate: Bool {
        duplicateURL || duplicateTitle
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("ブログを追加").font(.headline)

            TextField("タイトル", text: $title)
                .textFieldStyle(.roundedBorder)

            HStack {
                TextField("ブログのURL または RSSのURL", text: $urlString)
                    .textFieldStyle(.roundedBorder)
                Button("取得") {
                    isDiscovering = true
                    discoveryFailed = false
                    Task {
                        defer { isDiscovering = false }
                        do {
                            let found = try await discoverFeed(from: urlString)
                            urlString = found.feedURL
                            if title.isEmpty { title = found.title }
                        } catch {
                            discoveryFailed = true
                        }
                    }
                }
                .disabled(urlString.isEmpty || isDiscovering)
                if isDiscovering { ProgressView().controlSize(.small) }
            }

            Picker("カテゴリー", selection: $selectedCategory) {
                Text("なし").tag(Category?.none)
                ForEach(categories) { category in
                    Text(category.name).tag(Category?.some(category))
                }
            }

            if duplicateURL {
                Text("このURLは既に登録されています")
                    .font(.caption)
                    .foregroundStyle(.red)
            } else if duplicateTitle {
                Text("同じタイトルのブログが既に登録されています")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            
            if discoveryFailed {
                Text("RSSが見つかりませんでした。RSSのURLを直接入力してください")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            
            HStack {
                Spacer()
                Button("キャンセル") { dismiss() }
                Button("追加") {
                    let feed = Feed(title: title, urlString: urlString, category: selectedCategory)
                    context.insert(feed)
                    dismiss()
                    Task { await refresh(feed: feed, context: context) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(title.isEmpty || urlString.isEmpty || isDuplicate)
            }
        }
        .padding()
        .frame(width: 360)
    }
}
