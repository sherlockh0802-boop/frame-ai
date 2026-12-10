import Foundation

enum BaseShape: String, Codable, CaseIterable, Identifiable {
    case wellington, boston, round, square, oval, fox, brow, crownPanto
    var id: String { rawValue }
    var label: String {
        switch self {
        case .wellington: "ウェリントン"
        case .boston: "ボストン"
        case .round: "ラウンド"
        case .square: "スクエア"
        case .oval: "オーバル"
        case .fox: "フォックス"
        case .brow: "ブロウ"
        case .crownPanto: "クラウンパント"
        }
    }
}

enum RimType: String, Codable, CaseIterable, Identifiable {
    case fullRim, halfRim, rimless, underRim
    var id: String { rawValue }
}

enum RimThickness: String, Codable, CaseIterable, Identifiable {
    case thin, standard, thick, extraThick
    var id: String { rawValue }
}

enum EyewearMaterial: String, Codable, CaseIterable, Identifiable {
    case acetate, titanium, betaTitanium, stainless, tr90, wood, combination
    var id: String { rawValue }
    var isMetallic: Bool { [.titanium, .betaTitanium, .stainless].contains(self) }
}

enum EyewearFinish: String, Codable, CaseIterable, Identifiable {
    case gloss, matte, hairline, satin, antique, polish
    var id: String { rawValue }
}

enum EyewearPattern: String, Codable, CaseIterable, Identifiable {
    case none, tortoiseshell, marble, stripe, woodgrain, twoTone, gradient
    var id: String { rawValue }
}

enum RecommendationDirection: String, Codable, CaseIterable, Identifiable {
    case bestMatch = "BEST_MATCH"
    case yourStyle = "YOUR_STYLE"
    case balanced = "BALANCED"
    var id: String { rawValue }
}

enum DesiredImpression: String, Codable, CaseIterable, Identifiable {
    case intellectual = "知的・スマート"
    case gentle = "優しい・親しみやすい"
    case refined = "洗練・都会的"
    case trustworthy = "信頼感・誠実"
    case creative = "個性的・クリエイティブ"
    case natural = "軽やか・ナチュラル"
    case powerful = "力強い・存在感"
    case classic = "クラシック・上品"
    var id: String { rawValue }
    static let maxSelection = 3
    static var allLabels: [String] { allCases.map(\.rawValue) }
}
