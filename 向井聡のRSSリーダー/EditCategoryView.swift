//
//  EditCategoryView.swift
//  向井聡のRSSリーダー
//
//  Created by 向井聡 on 2026/12/27.
//

import SwiftUI
import SwiftData

struct EditCategoryView: View {
    let category: Category
    let categories: [Category]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var name: String

    init(category: Category, categories: [Category]) {
        self.category = category
        self.categories = categories
        _name = State(initialValue: category.name)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isDuplicate: Bool {
        categories.contains {
            $0.persistentModelID != category.persistentModelID
                && $0.name.localizedCaseInsensitiveCompare(trimmedName) == .orderedSame
        }
    }

    private var canSave: Bool {
        !trimmedName.isEmpty && !isDuplicate
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("カテゴリー名を変更")
                .font(.headline)

            TextField("カテゴリー名", text: $name)
                .onSubmit {
                    if canSave { save() }
                }

            if isDuplicate {
                Text("同じ名前のカテゴリーが既にあります。")
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("キャンセル") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("保存") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
        }
        .padding()
        .frame(width: 340)
    }

    private func save() {
        category.name = trimmedName
        try? context.save()
        dismiss()
    }
}
