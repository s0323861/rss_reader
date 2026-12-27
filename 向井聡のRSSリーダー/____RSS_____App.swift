//
//  ____RSS_____App.swift
//  向井聡のRSSリーダー
//
//  Created by 向井聡 on 2026/12/22.
//

import SwiftUI
import SwiftData

@main
struct ____RSS_____App: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [Category.self, Feed.self, Article.self])
    }
}
