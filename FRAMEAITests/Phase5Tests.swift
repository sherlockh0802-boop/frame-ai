import XCTest
@testable import FRAMEAI

final class Phase5Tests: XCTestCase {

    // MARK: Comparison list logic: max 4, no duplicates, pin behaviour
    func testComparisonLogic() {
        var ids: [UUID] = []
        let a = UUID(), b = UUID(), c = UUID(), d = UUID(), e = UUID()
        XCTAssertEqual(ComparisonLogic.add(a, to: &ids), .added)
        XCTAssertEqual(ComparisonLogic.add(a, to: &ids), .alreadyPresent)
        _ = ComparisonLogic.add(b, to: &ids)
        _ = ComparisonLogic.add(c, to: &ids)
        _ = ComparisonLogic.add(d, to: &ids)
        XCTAssertEqual(ComparisonLogic.add(e, to: &ids), .full)
        XCTAssertEqual(ids.count, 4)

        // Pin: pinned design becomes the left slot even when not first
        XCTAssertEqual(ComparisonLogic.leftDesignId(ids: ids, pinned: c), c)
        XCTAssertEqual(ComparisonLogic.rightDesignIds(ids: ids, pinned: c), [a, b, d])
        // No pin: first is left
        XCTAssertEqual(ComparisonLogic.leftDesignId(ids: ids, pinned: nil), a)

        // Removing the pinned design falls back to the first remaining
        var pinned: UUID? = c
        ComparisonLogic.remove(c, from: &ids, pinned: &pinned)
        XCTAssertEqual(pinned, a)
        XCTAssertEqual(ids, [a, b, d])
    }

    func testComparisonReorder() {
        let a = UUID(), b = UUID(), c = UUID()
        let moved = ComparisonLogic.move([a, b, c], from: IndexSet(integer: 0), to: 3)
        XCTAssertEqual(moved, [b, c, a])
    }

    // MARK: Comparison stylist reports real parameter differences
    func testComparisonStylistDifferences() {
        let a = EyewearDesign(name: "a", baseShape: .wellington, material: .acetate, colorHex: "#111111")
        let b = EyewearDesign(name: "b", baseShape: .round, material: .titanium, colorHex: "#999999", finish: .matte)
        let diffs = ComparisonStylist.differences(between: a, and: b)
        XCTAssertTrue(diffs.contains { $0.contains("形状") })
        XCTAssertTrue(diffs.contains { $0.contains("素材") })
        let identical = ComparisonStylist.differences(between: a, and: a)
        XCTAssertEqual(identical.count, 1)  // the "no real difference" message
    }

    // MARK: Categories: add / rename rules / protected category
    func testCategoryStoreRules() {
        let original = CollectionCategoryStore.categories
        defer { CollectionCategoryStore.categories = original }
        CollectionCategoryStore.categories = CollectionCategoryStore.initialCategories

        XCTAssertTrue(CollectionCategoryStore.add("旅行用"))
        XCTAssertFalse(CollectionCategoryStore.add("旅行用"))     // duplicate
        XCTAssertFalse(CollectionCategoryStore.add("すべて"))     // filter name reserved
        XCTAssertFalse(CollectionCategoryStore.rename("お気に入り", to: "好き"))  // protected
        XCTAssertTrue(CollectionCategoryStore.rename("旅行用", to: "外出用"))
        XCTAssertTrue(CollectionCategoryStore.categories.contains("外出用"))
        XCTAssertFalse(CollectionCategoryStore.delete("お気に入り"))  // protected
        XCTAssertTrue(CollectionCategoryStore.delete("外出用"))
    }

    // MARK: CollectionItem Phase 5 fields default honestly
    func testCollectionItemDefaults() {
        let item = CollectionItem(designId: UUID(), title: "t")
        XCTAssertFalse(item.hasScores)
        XCTAssertEqual(item.stylistComment, "")
        XCTAssertEqual(item.sortOrder, 0)
        let scored = CollectionItem(designId: UUID(), title: "t", scoreTotal: 88, stylistComment: "AI STYLIST: ...")
        XCTAssertTrue(scored.hasScores)
    }
}
