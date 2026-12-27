//
//  ContentView.swift
//  向井聡のRSSリーダー
//
//  Created by 向井聡 on 2026/12/22.
//

import Foundation
import SwiftUI
import SwiftData
import UniformTypeIdentifiers   // ← 追加

// ← ここ。struct の外に書く
enum SidebarSelection: Hashable {
    case today // ← 追加
    case all
    case readLater
    case recentlyRead   // ← 追加
    case category(Category)
    case feed(Feed)
}

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Category.name) private var categories: [Category]
    @Query(sort: \Feed.title) private var allFeeds: [Feed]   // ← 追加
    @Query private var allArticles: [Article]
    @State private var selection: SidebarSelection? = .all
    @State private var showingAddFeed = false
    @State private var showingAddCategory = false
    @State private var selectedArticle: Article? // ← 追加
    @State private var editingFeed: Feed?
    @State private var isRefreshingAll = false
    @State private var didAutoRefresh = false
    @State private var showingOPMLImporter = false
    @State private var showingOPMLExporter = false
    @State private var exportDocument = OPMLDocument(text: "")
    @State private var importMessage = ""
    @State private var showingImportMessage = false
    @State private var editingCategory: Category?
    @State private var deletingCategory: Category?
    
    private var uncategorizedFeeds: [Feed] {
        allFeeds.filter { $0.category == nil }
    }
   
    private var unreadTodayCount: Int {
        allArticles.filter { !$0.isRead && Calendar.current.isDateInToday($0.publishedAt) }.count
    }
    private var unreadAllCount: Int {
        allArticles.filter { !$0.isRead }.count
    }
    private var unreadReadLaterCount: Int {
        allArticles.filter { !$0.isRead && $0.isReadLater }.count
    }
    private func unreadCount(for category: Category) -> Int {
        category.feeds.reduce(0) { $0 + $1.articles.filter { !$0.isRead }.count }
    }
    private var unreadUncategorizedCount: Int {
        uncategorizedFeeds.reduce(0) { $0 + $1.articles.filter { !$0.isRead }.count }
    }
    
    private func refreshAll() async {
        guard !isRefreshingAll else { return }
        isRefreshingAll = true
        defer { isRefreshingAll = false }
        for feed in allFeeds {
            await refresh(feed: feed, context: context)
        }
    }

    private func normalizedTitle(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func normalizedURLString(_ string: String) -> String {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed) else {
            return trimmed.lowercased()
        }
        components.scheme = "https"
        components.host = components.host?.lowercased()
        if components.path.count > 1, components.path.hasSuffix("/") {
            components.path.removeLast()
        }
        components.fragment = nil
        return components.string?.lowercased() ?? trimmed.lowercased()
    }

    private func deleteCategoryOnly(_ category: Category) {
        if case .category(let selectedCategory) = selection,
           selectedCategory.persistentModelID == category.persistentModelID {
            selection = .all
        }

        let feeds = category.feeds
        for feed in feeds {
            feed.category = nil
        }
        context.delete(category)
        try? context.save()
    }

    private func deleteCategoryWithFeeds(_ category: Category) {
        if case .category(let selectedCategory) = selection,
           selectedCategory.persistentModelID == category.persistentModelID {
            selection = .all
        }
        if selectedArticle?.feed?.category?.persistentModelID
            == category.persistentModelID {
            selectedArticle = nil
        }

        let feeds = category.feeds
        for feed in feeds {
            context.delete(feed)
        }
        context.delete(category)
        try? context.save()
    }
    
    private func importOPML(from url: URL) {
        let isAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if isAccessing {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let data = try Data(contentsOf: url)
            let imported = OPMLService.parse(data: data)

            guard !imported.entries.isEmpty || !imported.categoryNames.isEmpty else {
                importMessage = "OPMLの中にブログが見つかりませんでした。"
                showingImportMessage = true
                return
            }

            var categoriesByName = categories.reduce(into: [String: Category]()) {
                if $0[$1.name] == nil {
                    $0[$1.name] = $1
                }
            }

            func category(named rawName: String?) -> Category? {
                guard let name = rawName?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                      !name.isEmpty else {
                    return nil
                }
                if let existing = categoriesByName[name] {
                    return existing
                }
                let newCategory = Category(name: name)
                context.insert(newCategory)
                categoriesByName[name] = newCategory
                return newCategory
            }

            for name in imported.categoryNames {
                _ = category(named: name)
            }

            var existingTitles = Set(allFeeds.map { normalizedTitle($0.title) })
            var existingURLs = Set(allFeeds.map { normalizedURLString($0.urlString) })
            var addedFeeds: [Feed] = []
            var skippedCount = 0

            for entry in imported.entries {
                let title = entry.title.trimmingCharacters(in: .whitespacesAndNewlines)
                let urlString = entry.urlString.trimmingCharacters(in: .whitespacesAndNewlines)

                guard !title.isEmpty,
                      let parsedURL = URL(string: urlString),
                      parsedURL.scheme != nil,
                      parsedURL.host != nil else {
                    skippedCount += 1
                    continue
                }

                let titleKey = normalizedTitle(title)
                let urlKey = normalizedURLString(urlString)
                guard !existingTitles.contains(titleKey),
                      !existingURLs.contains(urlKey) else {
                    skippedCount += 1
                    continue
                }

                let feed = Feed(
                    title: title,
                    urlString: urlString,
                    category: category(named: entry.categoryName)
                )
                context.insert(feed)
                addedFeeds.append(feed)
                existingTitles.insert(titleKey)
                existingURLs.insert(urlKey)
            }

            try context.save()

            if addedFeeds.isEmpty {
                importMessage = "新しく追加されたブログはありませんでした。"
            } else {
                importMessage = "\(addedFeeds.count)件のブログを追加しました。\n記事の取得を開始しました。"
            }
            if skippedCount > 0 {
                importMessage += "\n重複などで\(skippedCount)件をスキップしました。"
            }
            showingImportMessage = true

            Task {
                for feed in addedFeeds {
                    await refresh(feed: feed, context: context)
                }
            }
        } catch {
            importMessage = "OPMLを読み込めませんでした。\n\(error.localizedDescription)"
            showingImportMessage = true
        }
    }
    
    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section {
                    Label("Today", systemImage: "sun.max")
                        .badge(unreadTodayCount)
                        .tag(SidebarSelection.today)
                    Label("Read later", systemImage: "bookmark")
                        .badge(unreadReadLaterCount)
                        .tag(SidebarSelection.readLater)
                    Label("最近読んだ", systemImage: "clock.arrow.circlepath")
                        .tag(SidebarSelection.recentlyRead)
                }
                Section("Feeds") {
                    Label("All", systemImage: "list.bullet")
                        .badge(unreadAllCount)
                        .tag(SidebarSelection.all)
                    ForEach(categories) { category in
                        DisclosureGroup {
                            ForEach(category.feeds) { feed in
                                FeedRow(feed: feed, editingFeed: $editingFeed)
                                }
                        } label: {
                            HStack {
                                Text(category.name)
                                Spacer()
                                UnreadCount(count: unreadCount(for: category))
                            }
                            .tag(SidebarSelection.category(category))
                            .contextMenu {
                                Button("名前を変更…") {
                                    editingCategory = category
                                }
                                Divider()
                                Button("削除…", role: .destructive) {
                                    deletingCategory = category
                                }
                            }
                        }
                    }
                    
                    // ← ここから追加
                    if !uncategorizedFeeds.isEmpty {
                        DisclosureGroup {
                            ForEach(uncategorizedFeeds) { feed in
                                FeedRow(feed: feed, editingFeed: $editingFeed)
                            }
                        } label: {
                            HStack {
                                Text("カテゴリーなし")
                                Spacer()
                                UnreadCount(count: unreadUncategorizedCount)
                            }
                        }
                    }
                    // ← ここまで
                    
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 240)
            .toolbar {
                ToolbarItemGroup {
                    Button { showingAddCategory = true } label: {
                        Image(systemName: "folder.badge.plus")
                    }
                    .help("カテゴリーを追加")

                    Button { showingAddFeed = true } label: {
                        Image(systemName: "plus")
                    }
                    .help("ブログを追加")

                    
                    
                    Menu {
                        Button {
                            showingOPMLImporter = true
                        } label: {
                            Label("OPMLをインポート…", systemImage: "square.and.arrow.down")
                        }
                        Button {
                            exportDocument = OPMLDocument(
                                text: OPMLService.makeOPML(
                                    categories: categories,
                                    uncategorizedFeeds: uncategorizedFeeds
                                )
                            )
                            showingOPMLExporter = true
                        } label: {
                            Label("OPMLをエクスポート…", systemImage: "square.and.arrow.up")
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                    }
                    .help("OPMLのインポートとエクスポート")
  
                    
                    
                    Button {
                        Task { await refreshAll() }
                    } label: {
                        if isRefreshingAll {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .disabled(isRefreshingAll)
                    .help("すべてのブログを更新")
                }
            }
        } content: {
            ArticleListView(selection: selection ?? .all, selectedArticle: $selectedArticle)
                .navigationSplitViewColumnWidth(min: 300, ideal: 360)
        } detail: {
            if let article = selectedArticle {
                ArticleDetailView(article: article)
            } else {
                Text("記事を選択してください")
            }
        }
        .sheet(isPresented: $showingAddFeed) { AddFeedView(categories: categories) }
        .sheet(isPresented: $showingAddCategory) { AddCategoryView() }
        .sheet(item: $editingFeed) { feed in
            EditFeedView(feed: feed, categories: categories)
        }
        .sheet(item: $editingCategory) { category in
            EditCategoryView(category: category, categories: categories)
        }
        .confirmationDialog(
            "カテゴリーを削除",
            isPresented: Binding(
                get: { deletingCategory != nil },
                set: { if !$0 { deletingCategory = nil } }
            ),
            titleVisibility: .visible,
            presenting: deletingCategory
        ) { category in
            Button("カテゴリーだけ削除") {
                deleteCategoryOnly(category)
                deletingCategory = nil
            }
            Button("ブログも一緒に削除", role: .destructive) {
                deleteCategoryWithFeeds(category)
                deletingCategory = nil
            }
            Button("キャンセル", role: .cancel) {
                deletingCategory = nil
            }
        } message: { category in
            Text("「\(category.name)」を削除します。ブログを残す場合は「カテゴリーなし」に移動します。")
        }
        
        .fileImporter(
            isPresented: $showingOPMLImporter,
            allowedContentTypes: [.opml, .xml]
        ) { result in
            switch result {
            case .success(let url):
                importOPML(from: url)
            case .failure(let error):
                importMessage = "ファイルを開けませんでした。\n\(error.localizedDescription)"
                showingImportMessage = true
            }
        }
        .fileExporter(
            isPresented: $showingOPMLExporter,
            document: exportDocument,
            contentType: .opml,
            defaultFilename: "subscriptions"
        ) { _ in }
        .alert("OPMLインポート", isPresented: $showingImportMessage) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(importMessage)
        }
        
        .task {
            guard !didAutoRefresh else { return }
            didAutoRefresh = true
            await refreshAll()
        }
        .onChange(of: selection) {
            selectedArticle = nil
        }
    }
}

struct ArticleListView: View {
    let selection: SidebarSelection
    @Query(sort: \Article.publishedAt, order: .reverse) private var allArticles: [Article]
    @Binding var selectedArticle: Article? // ← @State から変更
    @State private var hiddenReadIDs: Set<PersistentIdentifier> = []
    @State private var didCaptureHiddenReadIDs = false
    @State private var searchText = ""

    var articles: [Article] {
        switch selection {
        case .today:
            return allArticles.filter { Calendar.current.isDateInToday($0.publishedAt) }
        case .all: return allArticles
        case .readLater: return allArticles.filter { $0.isReadLater }
        case .recentlyRead:
            return allArticles
                .filter { $0.isRead }
                .sorted { ($0.readAt ?? $0.publishedAt) > ($1.readAt ?? $1.publishedAt) }
        case .category(let c): return allArticles.filter { $0.feed?.category == c }
        case .feed(let f): return allArticles.filter { $0.feed == f }
        }
    }

    private var searchedArticles: [Article] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return articles }

        let terms = query
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)

        return articles.filter { article in
            let haystack = [
                article.title.plainText,
                article.summary.plainText,
                article.content.plainText,
                article.feed?.title ?? ""
            ].joined(separator: "\n")

            return terms.allSatisfy { haystack.localizedStandardContains($0) }
        }
    }
    
    private var visibleArticles: [Article] {
        if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return searchedArticles
        }
        if case .readLater = selection { return searchedArticles }
        if case .recentlyRead = selection { return searchedArticles }
        return searchedArticles.filter { article in
            !article.isRead
                || !hiddenReadIDs.contains(article.persistentModelID)
                || article.persistentModelID == selectedArticle?.persistentModelID
        }
    }
    
    var body: some View {
        List(visibleArticles, selection: $selectedArticle) { article in
            HStack(alignment: .top, spacing: 8) {
                Button {
                    article.isReadLater.toggle()
                } label: {
                    Image(systemName: article.isReadLater ? "bookmark.fill" : "bookmark")
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(article.feed?.title ?? "")
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text(article.publishedAt, format: .dateTime.month().day())
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Text(article.title.plainText)
                        .fontWeight(article.isRead ? .regular : .bold)
                    Text(article.summary.plainText)
                        .lineLimit(2).foregroundStyle(.secondary)
                }

                if let thumbnailURL = article.thumbnailURL {
                    AsyncImage(url: thumbnailURL) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill()
                        default:
                            ZStack {
                                Color.secondary.opacity(0.12)
                                Image(systemName: "photo")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
            .tag(article)
            .contextMenu {
                Button(article.isRead ? "未読にする" : "既読にする") {
                    article.setRead(!article.isRead)
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("すべて既読") {
                    for article in visibleArticles {
                        article.setRead(true)
                    }
                    hiddenReadIDs.formUnion(visibleArticles.map { $0.persistentModelID })
                    if selection != .readLater {
                        selectedArticle = nil
                    }
                }
                .disabled(selection == .recentlyRead
                    || visibleArticles.allSatisfy { $0.isRead })
            }
        }
        .onAppear {
            guard !didCaptureHiddenReadIDs else { return }
            didCaptureHiddenReadIDs = true
            hiddenReadIDs = Set(
                allArticles.filter { $0.isRead }.map { $0.persistentModelID }
            )
        }
        .overlay {
            if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               visibleArticles.isEmpty {
                ContentUnavailableView.search(text: searchText)
            }
        }
        .searchable(text: $searchText, placement: .toolbar, prompt: "記事を検索")
        .onChange(of: searchText) { _, _ in
            if let selected = selectedArticle,
               !visibleArticles.contains(where: {
                   $0.persistentModelID == selected.persistentModelID
               }) {
                selectedArticle = nil
            }
        }
    }
}

struct FeedRow: View {
    let feed: Feed
    @Binding var editingFeed: Feed?
    @Environment(\.modelContext) private var context

    private var unreadCount: Int {
        feed.articles.filter { !$0.isRead }.count
    }

    private var faviconURL: URL? {
        guard let url = URL(string: feed.urlString),
              let scheme = url.scheme, let host = url.host else { return nil }
        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        components.port = url.port
        components.path = "/favicon.ico"
        return components.url
    }

    var body: some View {
        HStack(spacing: 6) {
            AsyncImage(url: faviconURL) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFit()
                } else {
                    Image(systemName: "globe").foregroundStyle(.secondary)
                }
            }
            .frame(width: 16, height: 16)

            Text(feed.title).lineLimit(1)
            Spacer()
            UnreadCount(count: unreadCount)
        }
        .tag(SidebarSelection.feed(feed))
        .contextMenu {
            Button("編集…") { editingFeed = feed }
            Button("更新") {
                Task { await refresh(feed: feed, context: context) }
            }
            Divider()
            Button("削除", role: .destructive) { context.delete(feed) }
        }
    }
}

extension String {
    var plainText: String {
        // HTMLタグを取り除く
        var result = replacingOccurrences(of: "<[^>]+>", with: " ",
                                          options: .regularExpression)

        // &#160; や &#xA0; のような数値文字参照を戻す
        while let range = result.range(of: "&#(x[0-9A-Fa-f]+|[0-9]+);",
                                       options: .regularExpression) {
            let digits = result[range].dropFirst(2).dropLast()
            let value: UInt32?
            if digits.first == "x" || digits.first == "X" {
                value = UInt32(digits.dropFirst(), radix: 16)
            } else {
                value = UInt32(digits)
            }
            if let value, let scalar = UnicodeScalar(value) {
                result.replaceSubrange(range, with: String(scalar))
            } else {
                result.replaceSubrange(range, with: " ")
            }
        }

        // &nbsp; のような名前付き文字参照を戻す
        let entities: [(String, String)] = [
            ("&nbsp;", " "), ("&ensp;", " "), ("&emsp;", " "),
            ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"),
            ("&hellip;", "…"), ("&mdash;", "—"), ("&ndash;", "–"),
            ("&copy;", "©"), ("&amp;", "&")
        ]
        for (entity, replacement) in entities {
            result = result.replacingOccurrences(of: entity, with: replacement)
        }

        // 連続する空白を1つにまとめる
        return result
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension Article {
    func setRead(_ read: Bool) {
        if read && !isRead {
            readAt = Date()
        } else if !read {
            readAt = nil
        }
        isRead = read
    }
}

extension Article {
    var thumbnailURL: URL? {
        for html in [content, summary] {
            guard let regex = try? NSRegularExpression(
                    pattern: "<img[^>]+src\\s*=\\s*[\"']([^\"']+)[\"']",
                    options: .caseInsensitive),
                  let match = regex.firstMatch(
                    in: html, range: NSRange(html.startIndex..., in: html)),
                  let range = Range(match.range(at: 1), in: html) else { continue }

            let src = String(html[range])
                .replacingOccurrences(of: "&amp;", with: "&")
            if src.hasPrefix("data:") { continue }
            return URL(string: src, relativeTo: URL(string: link))?.absoluteURL
        }
        return nil
    }
}

struct UnreadCount: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Text("\(count)")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }
}
