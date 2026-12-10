import Foundation
import Security

// MARK: - Improvement model

/// One concrete, applicable change (e.g. front width -2mm, rim thickness -> standard).
struct ParameterChange: Equatable {
    var target: String   // "front.widthAdjustment" / "rimThickness" / "baseShape" / "material" / "colorHex" / "bridge.width" / "temple.thickness"
    var label: String    // human-readable, shown in the UI
    var stringValue: String? = nil
    var doubleValue: Double? = nil
}

struct ImprovementSuggestion: Identifiable, Equatable {
    var id = UUID()
    var title: String
    var detail: String          // AI STYLIST's explanation, with the ratio basis
    var changes: [ParameterChange]

    static func == (a: ImprovementSuggestion, b: ImprovementSuggestion) -> Bool { a.id == b.id }
}

enum ImprovementApplier {
    /// Applies ONLY the declared changes. Nothing else on the design is touched.
    static func apply(_ suggestion: ImprovementSuggestion, to design: EyewearDesign) {
        for change in suggestion.changes {
            switch change.target {
            case "front.widthAdjustment":
                if let v = change.doubleValue { var p = design.frontPart; p.widthAdjustment = v; design.frontPart = p }
            case "front.heightAdjustment":
                if let v = change.doubleValue { var p = design.frontPart; p.heightAdjustment = v; design.frontPart = p }
            case "rimThickness": if let v = change.stringValue { design.rimThickness = v }
            case "rimType": if let v = change.stringValue { design.rimType = v }
            case "baseShape": if let v = change.stringValue { design.baseShape = v }
            case "material":
                if let v = change.stringValue, let m = EyewearMaterial(rawValue: v) {
                    // Keep the material x finish rule: fall back if needed.
                    let finish = MaterialFinishValidator.isCompatible(material: m, finish: design.finishValue)
                        ? design.finishValue
                        : MaterialFinishValidator.compatibleFinishes(for: m).first ?? design.finishValue
                    design.updateMaterialAndFinish(material: m, finish: finish)
                }
            case "finish": if let v = change.stringValue { design.finish = v }
            case "colorHex": if let v = change.stringValue { design.colorHex = v }
            case "bridge.width":
                if let v = change.doubleValue { var p = design.bridgePart; p.width = v; design.bridgePart = p }
            case "temple.thickness":
                if let v = change.stringValue { var p = design.templePart; p.thickness = v; design.templePart = p }
            default: break
            }
        }
    }
}

// MARK: - Local rule-based stylist (default, fully on-device)

enum LocalStylistEngine {
    static func commentary(metrics: FaceMetrics, design: EyewearDesign,
                           result: DiagnosisResult, desiredImpressions: [String]) -> String {
        var lines: [String] = []
        lines.append("AI STYLIST です。総合 \(result.total)点でした。まず良いところから。")
        let best = result.allReasons.max(by: { score(of: $0.category, in: result) < score(of: $1.category, in: result) })!
        lines.append("いちばん効いているのは「\(best.category)」（\(score(of: best.category, in: result))点）。\(best.reasons.last ?? "")")
        lines.append("率直に言うと、伸びしろは「\(result.weakestCategory)」です。\(weakestReason(in: result))")
        if !desiredImpressions.isEmpty {
            lines.append("希望された印象「\(desiredImpressions.joined(separator: "、"))」は、この案の方向性として意識しました。")
        }
        lines.append("下の改善案は、タップするまで何も変わりません。気になるものだけどうぞ。")
        return lines.joined(separator: "\n")
    }

    private static func score(of category: String, in r: DiagnosisResult) -> Int {
        switch category {
        case "顔との調和": return r.harmony
        case "サイズバランス": return r.size
        case "カラー・素材の調和": return r.materialColor
        default: return r.impression
        }
    }

    private static func weakestReason(in r: DiagnosisResult) -> String {
        switch r.weakestCategory {
        case "サイズバランス": return r.sizeReasons.last ?? ""
        case "顔との調和": return r.harmonyReasons.last ?? ""
        case "カラー・素材の調和": return r.materialColorReasons.last ?? ""
        default: return r.impressionReasons.last ?? ""
        }
    }

    /// Builds up to 3 concrete, one-tap improvements from the scoring rules.
    static func improvements(metrics: FaceMetrics, design: EyewearDesign,
                             result: DiagnosisResult, desiredImpressions: [String]) -> [ImprovementSuggestion] {
        var suggestions: [ImprovementSuggestion] = []

        // 1) Size: move the front width toward the ideal ratio.
        if result.size < 92 {
            let ideal = metrics.pdRatio * 2.15
            let deltaMM = (ideal - design.frontPartWidthRatio) * 140
            let target = min(6, max(-6, (design.frontPart.widthAdjustment + deltaMM * 10).rounded() / 10))
            if abs(target - design.frontPart.widthAdjustment) >= 0.5 {
                suggestions.append(ImprovementSuggestion(
                    title: "フロント幅を理想に寄せる（\(String(format: "%+.1f", target - design.frontPart.widthAdjustment)) mm）",
                    detail: "瞳孔間距離比 \(String(format: "%.2f", metrics.pdRatio)) に対する理想幅との差を埋めます。サイズバランスは現在 \(result.size)点です。",
                    changes: [ParameterChange(target: "front.widthAdjustment",
                                               label: "フロント幅 \(String(format: "%.1f", target)) mm", doubleValue: target)]))
            }
        }

        // 2) Harmony: long face -> a shape with vertical depth.
        if metrics.faceAspectRatio > 1.35 && !["wellington", "boston", "crownPanto"].contains(design.baseShape) {
            suggestions.append(ImprovementSuggestion(
                title: "形状をウェリントンに変える",
                detail: "顔の縦横比 \(String(format: "%.2f", metrics.faceAspectRatio)) は縦長寄りです。縦幅のある形状で縦長感をやわらげます。",
                changes: [ParameterChange(target: "baseShape", label: "形状：ウェリントン", stringValue: "wellington")]))
        } else if metrics.jawTaperRatio > 0.82 && !["round", "oval", "boston"].contains(design.baseShape) {
            suggestions.append(ImprovementSuggestion(
                title: "形状をボストンに変える",
                detail: "輪郭は顎まわりがしっかりしたタイプです。曲線的なボストンで強さをほどよく受け止めます。",
                changes: [ParameterChange(target: "baseShape", label: "形状：ボストン", stringValue: "boston")]))
        }

        // 3) Material/colour: brows close to eyes + extra-thick rim -> standard.
        if metrics.browToEyeRatio < 0.06 && design.rimThickness == "extraThick" {
            suggestions.append(ImprovementSuggestion(
                title: "リムを「標準」の太さに落とす",
                detail: "眉と目が近めの顔立ちでは、極太リムが目元を重く見せがちです。1段落とすと軽さが出ます。",
                changes: [ParameterChange(target: "rimThickness", label: "リム太さ：標準", stringValue: "standard")]))
        }

        // 4) Impression: first desired impression not yet reflected.
        if result.impression < 92, let first = desiredImpressions.first {
            switch first {
            case "軽やか・ナチュラル" where design.rimType != "rimless":
                suggestions.append(ImprovementSuggestion(
                    title: "リムレスで軽やかさを足す",
                    detail: "「軽やか・ナチュラル」には枠の存在感を消すリムレスが効きます。",
                    changes: [ParameterChange(target: "rimType", label: "リム構造：リムレス", stringValue: "rimless")]))
            case "洗練・都会的" where !["titanium", "betaTitanium"].contains(design.material):
                suggestions.append(ImprovementSuggestion(
                    title: "素材をチタンに変える",
                    detail: "「洗練・都会的」には金属の細い光沢が合います。仕上げは素材との適合を保ったまま切り替えます。",
                    changes: [ParameterChange(target: "material", label: "素材：チタン", stringValue: "titanium")]))
            case "力強い・存在感" where design.rimThickness != "extraThick":
                suggestions.append(ImprovementSuggestion(
                    title: "リムを「極太」にして存在感を出す",
                    detail: "「力強い・存在感」には太いリムの量感が直結します。",
                    changes: [ParameterChange(target: "rimThickness", label: "リム太さ：極太", stringValue: "extraThick")]))
            default:
                break
            }
        }

        // 5) Bridge: wide pupil distance benefits from a slightly wider bridge.
        if metrics.pdRatio > 0.47 && design.bridgePart.width < 20 {
            suggestions.append(ImprovementSuggestion(
                title: "ブリッジ幅を広げる（\(Int(design.bridgePart.width)) → 20 mm）",
                detail: "瞳孔間距離が広め（比 \(String(format: "%.2f", metrics.pdRatio))）なので、ブリッジを広げると目の位置がフレーム中心に寄ります。",
                changes: [ParameterChange(target: "bridge.width", label: "ブリッジ幅 20 mm", doubleValue: 20)]))
        }

        return Array(suggestions.prefix(3))
    }
}

// MARK: - Cloud AI abstraction (used ONLY with explicit consent)

/// What may be sent to the cloud: face RATIOS and design parameters only.
/// The photo itself, and any image data, are never included (by construction:
/// this struct has no image field).
struct CloudStylistPayload: Codable {
    var faceAspectRatio: Double
    var pdRatio: Double
    var browToEyeRatio: Double
    var jawTaperRatio: Double
    var desiredImpressions: [String]
    var designSummary: [String: String]
    var scores: [String: Int]
}

protocol CloudAIStylistClient {
    func fetchCommentary(payload: CloudStylistPayload) async throws -> String
}

enum CloudAIError: LocalizedError {
    case notConfigured
    case http(Int)
    case malformedResponse
    var errorDescription: String? {
        switch self {
        case .notConfigured: return "クラウドAIのエンドポイント／APIキーが未設定です"
        case .http(let code): return "クラウドAIがエラーを返しました（HTTP \(code)）"
        case .malformedResponse: return "クラウドAIの応答を読み取れませんでした"
        }
    }
}

/// Settings for the cloud client. The endpoint lives in UserDefaults;
/// the API key lives in the Keychain — never in UserDefaults or SwiftData.
enum CloudAISettings {
    private static let endpointKey = "frameAI.cloudAI.endpoint"
    static var endpoint: String {
        get { UserDefaults.standard.string(forKey: endpointKey) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: endpointKey) }
    }
    static var apiKey: String {
        get { KeychainStore.read(service: "frameAI.cloudAI", account: "apiKey") ?? "" }
        set { KeychainStore.write(newValue, service: "frameAI.cloudAI", account: "apiKey") }
    }
    static var isConfigured: Bool { !endpoint.isEmpty && !apiKey.isEmpty }
}

enum KeychainStore {
    static func write(_ value: String, service: String, account: String) {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service, kSecAttrAccount as String: account]
        SecItemDelete(query as CFDictionary)
        var attributes = query
        attributes[kSecValueData as String] = Data(value.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(attributes as CFDictionary, nil)
    }
    static func delete(service: String, account: String) {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service, kSecAttrAccount as String: account]
        SecItemDelete(query as CFDictionary)
    }
    static func read(service: String, account: String) -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service, kSecAttrAccount as String: account,
                                    kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

/// OpenAI-compatible chat endpoint client. Expects the endpoint to accept a
/// JSON POST with a Bearer key and to answer either {"commentary": "..."} or
/// an OpenAI-style choices array. Any failure throws, and the caller falls
/// back to the local engine.
struct OpenAICompatibleStylistClient: CloudAIStylistClient {
    var endpoint: String
    var apiKey: String

    func fetchCommentary(payload: CloudStylistPayload) async throws -> String {
        guard let url = URL(string: endpoint), !apiKey.isEmpty else { throw CloudAIError.notConfigured }
        // Phase 6 gateway: HTTPS is enforced here, immediately before sending.
        // The consent half of the gateway is enforced by AIStylistService,
        // which is the only caller and never invokes this client when
        // cloudAIConsent is false (spy-tested in Phase 4).
        try NetworkGateway.validate(url: url, consentGranted: true, consentName: "クラウドAI")
        let payloadData = try JSONEncoder().encode(payload)
        let payloadText = String(data: payloadData, encoding: .utf8) ?? "{}"
        let body: [String: Any] = [
            "model": "default",
            "messages": [
                ["role": "system", "content": "あなたはメガネのスタイリスト「AI STYLIST」です。顔比率とデザイン情報だけを根拠に、親しみやすく率直に解説してください。写真は送られていません。"],
                ["role": "user", "content": payloadText]
            ]
        ]
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw CloudAIError.http(http.statusCode)
        }
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let commentary = object["commentary"] as? String { return commentary }
            if let choices = object["choices"] as? [[String: Any]],
               let message = choices.first?["message"] as? [String: Any],
               let content = message["content"] as? String { return content }
        }
        throw CloudAIError.malformedResponse
    }
}

// MARK: - Facade

enum AIStylistSource: String {
    case local = "端末内エンジン"
    case cloud = "クラウドAI"
    case cloudFallback = "クラウドAI失敗のため端末内エンジン"
}

struct AIStylistService {
    var cloudClient: (any CloudAIStylistClient)?

    static func makeDefault() -> AIStylistService {
        AIStylistService(cloudClient: CloudAISettings.isConfigured
            ? OpenAICompatibleStylistClient(endpoint: CloudAISettings.endpoint, apiKey: CloudAISettings.apiKey)
            : nil)
    }

    /// The consent gate is absolute: with cloudAIConsent == false this function
    /// performs NO network access, whatever client is configured.
    func commentary(metrics: FaceMetrics, design: EyewearDesign, result: DiagnosisResult,
                    desiredImpressions: [String], cloudAIConsent: Bool) async -> (text: String, source: AIStylistSource) {
        let local = LocalStylistEngine.commentary(metrics: metrics, design: design, result: result,
                                                  desiredImpressions: desiredImpressions)
        guard cloudAIConsent, let cloudClient else { return (local, .local) }
        let payload = CloudStylistPayload(
            faceAspectRatio: metrics.faceAspectRatio, pdRatio: metrics.pdRatio,
            browToEyeRatio: metrics.browToEyeRatio, jawTaperRatio: metrics.jawTaperRatio,
            desiredImpressions: desiredImpressions,
            designSummary: ["baseShape": design.baseShape, "rimType": design.rimType,
                            "rimThickness": design.rimThickness, "material": design.material,
                            "colorHex": design.colorHex, "finish": design.finish, "pattern": design.pattern],
            scores: ["total": result.total, "harmony": result.harmony, "size": result.size,
                     "materialColor": result.materialColor, "impression": result.impression])
        do {
            let cloudText = try await cloudClient.fetchCommentary(payload: payload)
            return (cloudText, .cloud)
        } catch {
            return (local, .cloudFallback)
        }
    }

    /// Improvement suggestions are always generated locally (they must be
    /// applicable parameter changes, which the local rules guarantee).
    func improvements(metrics: FaceMetrics, design: EyewearDesign, result: DiagnosisResult,
                      desiredImpressions: [String]) -> [ImprovementSuggestion] {
        LocalStylistEngine.improvements(metrics: metrics, design: design, result: result,
                                        desiredImpressions: desiredImpressions)
    }
}
