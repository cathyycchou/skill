import SwiftUI
import AppKit

// MARK: - 主視窗

struct ContentView: View {
    @StateObject private var vm = SearchViewModel()
    @State private var showSettings = false

    var body: some View {
        VStack(spacing: 0) {
            // 頂部：描述輸入 + 設定按鈕
            DescriptionInputView(
                description: $vm.description,
                isAnalyzing: vm.isAnalyzing,
                isSearching: vm.isSearching,
                onSearch: { vm.search() },
                onSettings: { showSettings = true }
            )

            // AI 分析結果顯示
            if let strategy = vm.currentStrategy {
                StrategyBannerView(strategy: strategy, isSearching: vm.isSearching)
                Divider()
            }

            // 篩選列（來源 + 類型）
            if !vm.description.isEmpty {
                FilterBarView(sourceFilter: $vm.sourceFilter, typeFilter: $vm.typeFilter)
                Divider()
            }

            // 主內容
            Group {
                if vm.description.isEmpty {
                    EmptyPromptView(iCloudPath: vm.iCloudPath, oneDrivePath: vm.oneDrivePath)
                } else if vm.isAnalyzing {
                    AnalyzingView()
                } else if vm.results.isEmpty && !vm.isSearching {
                    NoResultsView(description: vm.description)
                } else {
                    ResultsListView(results: vm.results)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // 錯誤訊息
            if let err = vm.errorMessage {
                ErrorBannerView(message: err)
            }

            // 狀態列
            if !vm.description.isEmpty && !vm.isAnalyzing {
                StatusBarView(count: vm.results.count, isSearching: vm.isSearching)
            }
        }
        .frame(minWidth: 760, minHeight: 540)
        .sheet(isPresented: $showSettings) {
            SettingsView(apiKey: $vm.apiKey)
        }
    }
}

// MARK: - 描述輸入列

struct DescriptionInputView: View {
    @Binding var description: String
    let isAnalyzing: Bool
    let isSearching: Bool
    let onSearch: () -> Void
    let onSettings: () -> Void
    @FocusState private var focused: Bool

    var isBusy: Bool { isAnalyzing || isSearching }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkle.magnifyingglass")
                .foregroundColor(.accentColor)
                .font(.system(size: 18, weight: .medium))

            TextField("描述你要找的檔案，例如：去年台北出差的行銷簡報", text: $description)
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .focused($focused)
                .onSubmit { if !isBusy { onSearch() } }

            if !description.isEmpty && !isBusy {
                Button { description = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }

            Button(action: onSearch) {
                if isBusy {
                    ProgressView().scaleEffect(0.65).frame(width: 28, height: 28)
                } else {
                    Text("搜尋")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(description.isEmpty ? Color.secondary.opacity(0.2) : Color.accentColor)
                        .foregroundColor(description.isEmpty ? .secondary : .white)
                        .cornerRadius(6)
                }
            }
            .buttonStyle(.plain)
            .disabled(description.isEmpty || isBusy)

            Button(action: onSettings) {
                Image(systemName: "gear").foregroundColor(.secondary).font(.system(size: 15))
            }
            .buttonStyle(.plain)
            .help("設定 Anthropic API Key")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .onAppear { focused = true }
    }
}

// MARK: - AI 搜尋策略橫幅

struct StrategyBannerView: View {
    let strategy: SearchParams
    let isSearching: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "brain")
                .foregroundColor(.purple)
                .font(.system(size: 12))

            Text(strategy.explanation)
                .font(.system(size: 12))
                .foregroundColor(.secondary)

            Spacer()

            // 關鍵字 chips
            ForEach(strategy.keywords.prefix(5), id: \.self) { kw in
                Text(kw)
                    .font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Color.purple.opacity(0.12))
                    .foregroundColor(.purple)
                    .clipShape(Capsule())
            }

            if !strategy.fileTypes.isEmpty {
                Text(strategy.fileTypes.joined(separator: "/").uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
            }

            if isSearching {
                ProgressView().scaleEffect(0.5).frame(width: 14, height: 14)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(Color.purple.opacity(0.05))
    }
}

// MARK: - 篩選列

struct FilterBarView: View {
    @Binding var sourceFilter: CloudSource?
    @Binding var typeFilter: FileTypeFilter

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                FilterChip("全部來源", icon: "arrow.triangle.2.circlepath", selected: sourceFilter == nil) {
                    sourceFilter = nil
                }
                FilterChip("OneDrive", icon: "cloud", selected: sourceFilter == .oneDrive) {
                    sourceFilter = (sourceFilter == .oneDrive) ? nil : .oneDrive
                }
                FilterChip("iCloud", icon: "icloud", selected: sourceFilter == .iCloud) {
                    sourceFilter = (sourceFilter == .iCloud) ? nil : .iCloud
                }

                Divider().frame(height: 18).padding(.horizontal, 4)

                ForEach(FileTypeFilter.allCases, id: \.self) { type in
                    FilterChip(type.rawValue, icon: type.sfSymbol, selected: typeFilter == type) {
                        typeFilter = type
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
    }
}

struct FilterChip: View {
    let label: String; let icon: String; let selected: Bool; let action: () -> Void
    init(_ l: String, icon: String, selected: Bool, action: @escaping () -> Void) {
        label = l; self.icon = icon; self.selected = selected; self.action = action
    }
    var body: some View {
        Button(action: action) {
            Label(label, systemImage: icon)
                .font(.system(size: 12, weight: .medium))
                .labelStyle(.titleAndIcon)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(selected ? Color.accentColor : Color(NSColor.controlBackgroundColor))
                .foregroundColor(selected ? .white : .primary)
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(selected ? .clear : Color(NSColor.separatorColor), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 結果清單

struct ResultsListView: View {
    let results: [FileResult]
    var body: some View {
        List(results) { result in
            ResultRowView(result: result)
                .listRowInsets(EdgeInsets(top: 5, leading: 12, bottom: 5, trailing: 12))
                .listRowSeparator(.visible)
        }
        .listStyle(.plain)
    }
}

struct ResultRowView: View {
    let result: FileResult
    @State private var hovered = false

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: result.icon)
                .resizable().interpolation(.high)
                .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 3) {
                Text(result.name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Text(result.displayPath)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                Label(result.source.rawValue, systemImage: result.source == .oneDrive ? "cloud" : "icloud")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(result.source == .oneDrive ? .blue : Color(red: 0.05, green: 0.55, blue: 0.9))
                    .labelStyle(.titleAndIcon)
                Text(result.dateString)
                    .font(.system(size: 11)).foregroundColor(.secondary)
                Text(result.sizeString)
                    .font(.system(size: 11)).foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .background(hovered ? Color.accentColor.opacity(0.07) : Color.clear)
        .cornerRadius(6)
        .onHover { hovered = $0 }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(result.fileURL) }
        .contextMenu {
            Button("開啟") { NSWorkspace.shared.open(result.fileURL) }
            Button("在 Finder 中顯示") {
                NSWorkspace.shared.activateFileViewerSelecting([result.fileURL])
            }
            Divider()
            Button("複製路徑") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(result.path, forType: .string)
            }
            Button("複製檔名") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(result.name, forType: .string)
            }
        }
    }
}

// MARK: - 空狀態 / 中間狀態

struct EmptyPromptView: View {
    let iCloudPath: String?; let oneDrivePath: String?
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "sparkle.magnifyingglass")
                .font(.system(size: 56)).foregroundColor(.accentColor.opacity(0.4))
            Text("描述你要找的檔案").font(.title2).foregroundColor(.secondary)
            Text("例如：「去年台北出差的費用報表」「行銷部的 Q4 簡報」「上個月跟客戶的會議紀錄」")
                .font(.caption).foregroundColor(.secondary).multilineTextAlignment(.center)
                .frame(maxWidth: 400)
            VStack(spacing: 5) {
                ConnectionRow(ok: iCloudPath != nil, icon: "icloud.fill",
                    color: Color(red: 0.05, green: 0.55, blue: 0.9),
                    label: iCloudPath == nil ? "找不到 iCloud Drive" : "iCloud Drive 已連接")
                ConnectionRow(ok: oneDrivePath != nil, icon: "cloud.fill", color: .blue,
                    label: oneDrivePath == nil ? "找不到 OneDrive（請先安裝 OneDrive App）" : "OneDrive 已連接")
            }
        }
    }
}

struct ConnectionRow: View {
    let ok: Bool; let icon: String; let color: Color; let label: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundColor(ok ? .green : .red)
            Image(systemName: icon).foregroundColor(color)
            Text(label).font(.caption).foregroundColor(.secondary)
        }
    }
}

struct AnalyzingView: View {
    var body: some View {
        VStack(spacing: 16) {
            ProgressView().scaleEffect(1.3)
            Text("AI 分析中…").font(.headline).foregroundColor(.secondary)
            Text("正在理解你的描述並找出最佳搜尋策略").font(.caption).foregroundColor(.secondary)
        }
    }
}

struct NoResultsView: View {
    let description: String
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "doc.questionmark")
                .font(.system(size: 44)).foregroundColor(.secondary.opacity(0.5))
            Text("找不到符合的檔案").font(.headline).foregroundColor(.secondary)
            Text("試試換個描述方式，\n或確認 iCloud / OneDrive 已在本機完整同步。")
                .font(.caption).foregroundColor(.secondary).multilineTextAlignment(.center)
        }
    }
}

struct ErrorBannerView: View {
    let message: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
            Text(message).font(.system(size: 12)).foregroundColor(.primary)
            Spacer()
        }
        .padding(.horizontal, 14).padding(.vertical, 6)
        .background(Color.orange.opacity(0.1))
    }
}

struct StatusBarView: View {
    let count: Int; let isSearching: Bool
    var body: some View {
        HStack {
            if isSearching {
                Text("搜尋中…").font(.system(size: 11)).foregroundColor(.secondary)
            } else {
                Text(count == 0 ? "無結果" : "共找到 \(count) 個相關檔案")
                    .font(.system(size: 11)).foregroundColor(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 16).padding(.vertical, 5)
        .background(Color(NSColor.windowBackgroundColor))
    }
}

// MARK: - 設定視窗（API Key）

struct SettingsView: View {
    @Binding var apiKey: String
    @Environment(\.dismiss) var dismiss
    @State private var draft: String = ""
    @State private var showKey = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("設定").font(.title2).fontWeight(.semibold)

            VStack(alignment: .leading, spacing: 8) {
                Label("Anthropic API Key", systemImage: "key.fill")
                    .font(.headline)

                HStack {
                    Group {
                        if showKey {
                            TextField("sk-ant-...", text: $draft)
                        } else {
                            SecureField("sk-ant-...", text: $draft)
                        }
                    }
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13, design: .monospaced))

                    Button { showKey.toggle() } label: {
                        Image(systemName: showKey ? "eye.slash" : "eye")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                Text("用於 AI 分析你的描述，提取搜尋策略。\n未設定時仍可用基本關鍵字搜尋。")
                    .font(.caption).foregroundColor(.secondary)

                Link("前往 Anthropic Console 取得 API Key →",
                     destination: URL(string: "https://console.anthropic.com/")!)
                    .font(.caption)
            }

            Spacer()

            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.escape)
                Button("儲存") {
                    apiKey = draft.trimmingCharacters(in: .whitespaces)
                    dismiss()
                }
                .keyboardShortcut(.return)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 440, height: 260)
        .onAppear { draft = apiKey }
    }
}
