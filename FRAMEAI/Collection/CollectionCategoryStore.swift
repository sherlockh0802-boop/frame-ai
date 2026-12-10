import Foundation
import SwiftData

/// User-managed collection categories, stored in UserDefaults as a JSON list.
/// "すべて" is a filter, not a category, and is never stored.
/// "お気に入り" is the system category used by the heart buttons across the
/// app; it is protected from rename/delete so those flows never break.
enum CollectionCategoryStore {
    private static let key = "frameAI.collectionCategories"
    static let initialCategories = ["お気に入り", "普段使い", "仕事用", "個性的"]
    static let protectedCategories: Set<String> = ["お気に入り"]
    /// Where items land when their category is deleted.
    static let fallbackCategory = "普段使い"

    static var categories: [String] {
        get {
            guard let data = UserDefaults.standard.data(forKey: key),
                  let list = try? JSONDecoder().decode([String].self, from: data), !list.isEmpty
            else { return initialCategories }
            return list
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: key)
            }
        }
    }

    @discardableResult
    static func add(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed != "すべて", !categories.contains(trimmed) else { return false }
        categories = categories + [trimmed]
        return true
    }

    @discardableResult
    static func rename(_ old: String, to new: String) -> Bool {
        let trimmed = new.trimmingCharacters(in: .whitespaces)
        guard !protectedCategories.contains(old), !trimmed.isEmpty,
              trimmed != "すべて", !categories.contains(trimmed),
              let index = categories.firstIndex(of: old) else { return false }
        var list = categories
        list[index] = trimmed
        categories = list
        return true
    }

    @discardableResult
    static func delete(_ name: String) -> Bool {
        guard !protectedCategories.contains(name), categories.contains(name) else { return false }
        categories = categories.filter { $0 != name }
        return true
    }
}

/// Collection operations shared by My Collection and the detail sheet.
@MainActor
enum CollectionOperations {
    /// Duplicates an item AND its design (full 7-part snapshot copy), copying
    /// the render image file so deleting either copy never breaks the other.
    static func duplicate(item: CollectionItem, design: EyewearDesign, in context: ModelContext) -> CollectionItem {
        let copyDesign = EyewearDesignSnapshot(design).makeDesign()
        copyDesign.name = design.name + "（コピー）"
        context.insert(copyDesign)
        var imagePath = ""
        if !item.renderImagePath.isEmpty, let copied = LocalPhotoStore.duplicate(relativePath: item.renderImagePath) {
            imagePath = copied
        }
        let copy = CollectionItem(
            designId: copyDesign.id, title: item.title + "（コピー）", category: item.category,
            memo: item.memo, renderImagePath: imagePath,
            scoreTotal: item.scoreTotal, scoreHarmony: item.scoreHarmony, scoreSize: item.scoreSize,
            scoreMaterialColor: item.scoreMaterialColor, scoreImpression: item.scoreImpression,
            stylistComment: item.stylistComment, sortOrder: item.sortOrder + 0.5)
        context.insert(copy)
        try? context.save()
        return copy
    }

    /// Deletes an item and cleans up its render image — but only when no
    /// other item still references the same file.
    static func delete(item: CollectionItem, allItems: [CollectionItem], in context: ModelContext) {
        let path = item.renderImagePath
        context.delete(item)
        try? context.save()
        if !path.isEmpty, !allItems.contains(where: { $0.id != item.id && $0.renderImagePath == path }) {
            LocalPhotoStore.delete(relativePath: path)
        }
    }
}

