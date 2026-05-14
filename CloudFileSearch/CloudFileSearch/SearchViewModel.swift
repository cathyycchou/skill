import Foundation
import Combine

@MainActor
class SearchViewModel: ObservableObject {
    @Published var query = ""
    @Published var results: [FileResult] = []
    @Published var isSearching = false
    @Published var sourceFilter: CloudSource? = nil   // nil = 搜尋兩者
    @Published var typeFilter: FileTypeFilter = .all

    private(set) var iCloudPath: String?
    private(set) var oneDrivePath: String?

    private var searchTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    init() {
        detectCloudPaths()

        Publishers.CombineLatest3(
            $query.debounce(for: .milliseconds(350), scheduler: RunLoop.main).removeDuplicates(),
            $sourceFilter,
            $typeFilter
        )
        .sink { [weak self] _, _, _ in self?.search() }
        .store(in: &cancellables)
    }

    // MARK: - 偵測雲端路徑

    private func detectCloudPaths() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let fm = FileManager.default

        // iCloud Drive（新版 macOS Ventura+ 路徑優先）
        for candidate in [
            "\(home)/Library/CloudStorage/iCloudDrive",
            "\(home)/Library/Mobile Documents/com~apple~CloudDocs"
        ] {
            if fm.fileExists(atPath: candidate) {
                iCloudPath = candidate
                break
            }
        }

        // OneDrive：掃描 ~/Library/CloudStorage 找 OneDrive-* 目錄
        let cloudStorageURL = URL(fileURLWithPath: "\(home)/Library/CloudStorage")
        if let items = try? fm.contentsOfDirectory(at: cloudStorageURL, includingPropertiesForKeys: nil) {
            for item in items where item.lastPathComponent.lowercased().contains("onedrive") {
                oneDrivePath = item.path
                break
            }
        }
        // 備援：舊版 OneDrive 路徑
        if oneDrivePath == nil {
            for candidate in ["\(home)/OneDrive", "\(home)/OneDrive - Personal"] {
                if fm.fileExists(atPath: candidate) {
                    oneDrivePath = candidate
                    break
                }
            }
        }
    }

    // MARK: - 搜尋入口

    func search() {
        searchTask?.cancel()

        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else {
            results = []
            isSearching = false
            return
        }

        isSearching = true

        let capturedSource = sourceFilter
        let capturedType = typeFilter
        let icloud = iCloudPath
        let onedrive = oneDrivePath

        searchTask = Task {
            async let icResults: [FileResult] = {
                guard (capturedSource == nil || capturedSource == .iCloud), let p = icloud else {
                    return []
                }
                return await Self.runMdfind(keyword: q, inPath: p, source: .iCloud)
            }()

            async let odResults: [FileResult] = {
                guard (capturedSource == nil || capturedSource == .oneDrive), let p = onedrive else {
                    return []
                }
                return await Self.runMdfind(keyword: q, inPath: p, source: .oneDrive)
            }()

            var combined = await icResults + odResults

            if capturedType != .all {
                combined = combined.filter { $0.detectedType == capturedType }
            }

            combined.sort { $0.modifiedDate > $1.modifiedDate }

            guard !Task.isCancelled else { return }
            self.results = Array(combined.prefix(200))
            self.isSearching = false
        }
    }

    // MARK: - mdfind 執行（背景執行緒）

    private static func runMdfind(keyword: String, inPath path: String, source: CloudSource) async -> [FileResult] {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
                // -name 搜尋檔名，速度快且可靠
                proc.arguments = ["-name", keyword, "-onlyin", path]

                let outPipe = Pipe()
                proc.standardOutput = outPipe
                proc.standardError = Pipe()  // 靜默 stderr

                guard (try? proc.run()) != nil else {
                    continuation.resume(returning: [])
                    return
                }
                proc.waitUntilExit()

                let raw = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                let paths = raw
                    .components(separatedBy: "\n")
                    .filter { !$0.isEmpty && !$0.hasSuffix(".icloud") }  // 略過未下載的佔位符

                let fm = FileManager.default
                var out: [FileResult] = []
                for p in paths.prefix(150) {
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
                continuation.resume(returning: out)
            }
        }
    }
}
