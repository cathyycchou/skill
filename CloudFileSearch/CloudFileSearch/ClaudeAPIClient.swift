import Foundation

// 從自然語言描述中提取的搜尋參數
struct SearchParams {
    let keywords: [String]      // 2–5 個搜尋詞（中英文混合）
    let fileTypes: [String]     // 副檔名，例如 ["pdf", "pptx"]，空陣列 = 全部
    let dateFrom: Date?
    let dateTo: Date?
    let explanation: String     // 中文說明：AI 的搜尋策略摘要
}

enum ClaudeAPIError: LocalizedError {
    case noAPIKey
    case httpError(Int)
    case invalidJSON(String)
    case networkError(Error)

    var errorDescription: String? {
        switch self {
        case .noAPIKey:       return "尚未設定 Anthropic API Key"
        case .httpError(let c): return "API 錯誤 (HTTP \(c))"
        case .invalidJSON(let t): return "無法解析回應：\(t.prefix(80))"
        case .networkError(let e): return "網路錯誤：\(e.localizedDescription)"
        }
    }
}

// Decodable 結構對應 Claude Messages API 回應
private struct ClaudeResponse: Decodable {
    struct Block: Decodable { let type: String; let text: String }
    let content: [Block]
}

// Claude API 回傳的 JSON 結構
private struct RawParams: Decodable {
    let keywords: [String]
    let fileTypes: [String]
    let dateFrom: String?   // "YYYY-MM-DD" 或 null
    let dateTo: String?
    let explanation: String

    enum CodingKeys: String, CodingKey {
        case keywords, fileTypes, dateFrom, dateTo, explanation
    }
}

struct ClaudeAPIClient {

    private static let systemPrompt = """
    You are a file search assistant for macOS. Given the user's description of a file, extract search parameters.

    Reply ONLY with valid JSON in exactly this format (no markdown, no explanation outside JSON):
    {
      "keywords": ["keyword1", "keyword2"],
      "fileTypes": ["pdf", "pptx"],
      "dateFrom": "2024-01-01",
      "dateTo": "2024-12-31",
      "explanation": "搜尋策略說明（中文）"
    }

    Rules:
    - keywords: 2–5 terms. Include Chinese AND English equivalents. Most specific first.
      Example: description "去年台北出差費用" → ["台北出差", "費用", "expense", "taipei"]
    - fileTypes: extensions without dot. Only include if clearly implied. [] means all types.
      Presentations: pptx, ppt, key | Documents: pdf, docx, doc, pages | Images: jpg, jpeg, heic, png
      Spreadsheets: xlsx, xls, numbers, csv
    - dateFrom/dateTo: ISO dates if time period mentioned. Use null if not mentioned.
      "去年" → dateFrom: "{LAST_YEAR}-01-01", dateTo: "{THIS_YEAR}-01-01"
      "上個月" → dateFrom: first day of last month, dateTo: first day of this month
      "最近" → dateFrom: 30 days ago
    - explanation: 1–2 sentences in Traditional Chinese explaining the search strategy.

    Current date: \(ISO8601DateFormatter().string(from: Date()))
    """

    static func extractSearchParams(from description: String, apiKey: String) async throws -> SearchParams {
        guard !apiKey.isEmpty else { throw ClaudeAPIError.noAPIKey }

        let url = URL(string: "https://api.anthropic.com/v1/messages")!
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        let body: [String: Any] = [
            "model": "claude-haiku-4-5-20251001",
            "max_tokens": 400,
            "system": systemPrompt,
            "messages": [["role": "user", "content": description]]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw ClaudeAPIError.networkError(error)
        }

        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw ClaudeAPIError.httpError(http.statusCode)
        }

        let claude = try JSONDecoder().decode(ClaudeResponse.self, from: data)
        let rawText = claude.content.first?.text ?? ""

        // 支援 Claude 有時回傳 ```json ... ``` 包裝的情況
        let jsonText = extractJSON(from: rawText)
        guard let jsonData = jsonText.data(using: .utf8) else {
            throw ClaudeAPIError.invalidJSON(rawText)
        }

        do {
            let raw = try JSONDecoder().decode(RawParams.self, from: jsonData)
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withFullDate]
            return SearchParams(
                keywords: raw.keywords,
                fileTypes: raw.fileTypes,
                dateFrom: raw.dateFrom.flatMap { iso.date(from: $0) },
                dateTo: raw.dateTo.flatMap { iso.date(from: $0) },
                explanation: raw.explanation
            )
        } catch {
            throw ClaudeAPIError.invalidJSON(jsonText)
        }
    }

    // 從可能含 markdown 的文字中提取純 JSON
    private static func extractJSON(from text: String) -> String {
        // 嘗試去除 ```json ... ``` 包裝
        if let start = text.range(of: "{"),
           let end = text.range(of: "}", options: .backwards) {
            return String(text[start.lowerBound...end.upperBound])
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // 無 API Key 時的備援：直接用描述詞拆分當關鍵字
    static func fallbackParams(from description: String) -> SearchParams {
        let words = description
            .components(separatedBy: CharacterSet.whitespaces.union(.punctuationCharacters))
            .filter { $0.count >= 2 }
            .prefix(4)
        return SearchParams(
            keywords: Array(words),
            fileTypes: [],
            dateFrom: nil,
            dateTo: nil,
            explanation: "（未設定 API Key，使用描述中的詞彙直接搜尋）"
        )
    }
}
