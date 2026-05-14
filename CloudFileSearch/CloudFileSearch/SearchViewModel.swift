import Foundation
import Combine

@MainActor
class SearchViewModel: ObservableObject {
    // 輸入
    @Published var description = ""

    // 輸出
    @Published var results: [FileResult] = []
    @Published var isAnalyzing = false      // 正在呼叫 Claude API
    @Published var isSearching = false      // 正在執行 mdfind
    @Published var currentStrategy: SearchParams? = nil
    @Published var errorMessage: String? = nil

    // 篩選（仍保留供手動調整）
    @Published var sourceFilter: CloudSource? = nil
    @Published var typeFilter: FileTypeFilter = .all

    // API Key（存 UserDefaults）
    @Published var apiKey: String {
        didSet { UserDefaults.standard.set(apiKey, forKey: "anthropic_api_key") }
    }

    private(set) var iCloudPath: String?
    private(set) var oneDrivePath: String?

    private var searchTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    init() {
        apiKey = UserDefaults.standard.string(forKey: "anthropic_api_key") ?? ""
        detectCloudPaths()

        // 篩選變動時重跑（不重呼叫 AI，直接對 currentStrategy 重搜）
        Publishers.CombineLatest($sourceFilter, $typeFilter)
            .dropFirst()
            .sink { [weak self] _, _ in self?.rerunSearch() }
            .store(in: &cancellables)
    }

    // MARK: - 路徑偵測

    private func detectCloudPaths() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let fm = FileManager.default

        for p in ["\(home)/Library/CloudStorage/iCloudDrive",
                  "\(home)/Library/Mobile Documents/com~apple~CloudDocs"] {
            if fm.fileExists(atPath: p) { iCloudPath = p; break }
        }

        let cloudStorage = URL(fileURLWithPath: "\(home)/Library/CloudStorage")
        if let items = try? fm.contentsOfDirectory(at: cloudStorage, includingPropertiesForKeys: nil) {
            for item in items where item.lastPathComponent.lowercased().contains("onedrive") {
                oneDrivePath = item.path; break
            }
        }
        if oneDrivePath == nil {
            for p in ["\(home)/OneDrive", "\(home)/OneDrive - Personal"] {
                if fm.fileExists(atPath: p) { oneDrivePath = p; break }
            }
        }
    }

    // MARK: - 主搜尋入口（含 AI 分析）

    func search() {
        searchTask?.cancel()
        let desc = description.trimmingCharacters(in: .whitespaces)
        guard !desc.isEmpty else { results = []; currentStrategy = nil; return }

        isAnalyzing = true
        isSearching = false
        errorMessage = nil
        results = []

        let key = apiKey
        searchTask = Task {
            // Step 1：呼叫 Claude API 提取搜尋策略
            let params: SearchParams
            do {
                if key.isEmpty {
                    params = ClaudeAPIClient.fallbackParams(from: desc)
                } else {
                    params = try await ClaudeAPIClient.extractSearchParams(from: desc, apiKey: key)
                }
            } catch {
                if !Task.isCancelled {
                    self.errorMessage = error.localizedDescription
                    self.isAnalyzing = false
                    // 備援：直接用描述詞搜尋
                    let fallback = ClaudeAPIClient.fallbackParams(from: desc)
                    await self.runSearch(params: fallback)
                }
                return
            }

            guard !Task.isCancelled else { return }
            self.currentStrategy = params
            self.isAnalyzing = false

            // Step 2：執行 mdfind 搜尋
            await self.runSearch(params: params)
        }
    }

    // 篩選改變時，直接用現有 strategy 重搜
    private func rerunSearch() {
        guard let strategy = currentStrategy else { return }
        searchTask?.cancel()
        searchTask = Task { await runSearch(params: strategy) }
    }

    // MARK: - 執行多關鍵字搜尋

    private func runSearch(params: SearchParams) async {
        isSearching = true

        let paths = cloudPaths()
        var allResults: [FileResult] = []

        // 對每個關鍵字、每個路徑並行搜尋
        await withTaskGroup(of: [FileResult].self) { group in
            for keyword in params.keywords {
                for (path, source) in paths {
                    group.addTask {
                        await Self.mdfindSearch(keyword: keyword, inPath: path, source: source)
                    }
                }
            }
            for await batch in group {
                allResults.append(contentsOf: batch)
            }
        }

        guard !Task.isCancelled else { return }

        // 去重（同一路徑只保留一筆）
        var seen = Set<String>()
        var deduped = allResults.filter { seen.insert($0.path).inserted }

        // 依類型篩選
        let ft = typeFilter
        if ft != .all {
            deduped = deduped.filter { $0.detectedType == ft }
        } else if !params.fileTypes.isEmpty {
            // 用 AI 建議的類型篩選
            let exts = Set(params.fileTypes.map { $0.lowercased() })
            deduped = deduped.filter { exts.contains($0.fileURL.pathExtension.lowercased()) }
        }

        // 依日期篩選
        if let from = params.dateFrom {
            deduped = deduped.filter { $0.modifiedDate >= from }
        }
        if let to = params.dateTo {
            deduped = deduped.filter { $0.modifiedDate <= to }
        }

        // 依修改時間排序（最新優先）
        deduped.sort { $0.modifiedDate > $1.modifiedDate }

        self.results = Array(deduped.prefix(200))
        self.isSearching = false
    }

    private func cloudPaths() -> [(path: String, source: CloudSource)] {
        var out: [(String, CloudSource)] = []
        let wantIC = sourceFilter == nil || sourceFilter == .iCloud
        let wantOD = sourceFilter == nil || sourceFilter == .oneDrive
        if wantIC, let p = iCloudPath   { out.append((p, .iCloud)) }
        if wantOD, let p = oneDrivePath { out.append((p, .oneDrive)) }
        return out
    }

    // MARK: - mdfind 執行

    private static func mdfindSearch(keyword: String, inPath path: String, source: CloudSource) async -> [FileResult] {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
                proc.arguments = ["-name", keyword, "-onlyin", path]

                let pipe = Pipe()
                proc.standardOutput = pipe
                proc.standardError = Pipe()

                guard (try? proc.run()) != nil else { cont.resume(returning: []); return }
                proc.waitUntilExit()

                let raw = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                let paths = raw.components(separatedBy: "\n")
                    .filter { !$0.isEmpty && !$0.hasSuffix(".icloud") }

                let fm = FileManager.default
                var out: [FileResult] = []
                for p in paths.prefix(100) {
                    guard let attrs = try? fm.attributesOfItem(atPath: p) else { continue }
                    let url = URL(fileURLWithPath: p)
                    out.append(FileResult(
                        name: url.lastPathComponent,
                        path: p,
                        source: source,
                        detectedType: FileTypeFilter.detect(for: url.pathExtension),
                        size: (attrs[.size] as? Int64) ?? 0,
                        modifiedDate: (attrs[.modificationDate] as? Date) ?? Date()
                    ))
                }
                cont.resume(returning: out)
            }
        }
    }
}
