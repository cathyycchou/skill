import SwiftUI
import AppKit

// MARK: - 主視窗

struct ContentView: View {
    @StateObject private var vm = SearchViewModel()

    var body: some View {
        VStack(spacing: 0) {
            SearchBarView(query: $vm.query, isSearching: vm.isSearching)
            Divider()
            FilterBarView(sourceFilter: $vm.sourceFilter, typeFilter: $vm.typeFilter)
            Divider()

            Group {
                if vm.query.isEmpty {
                    EmptyPromptView(iCloudPath: vm.iCloudPath, oneDrivePath: vm.oneDrivePath)
                } else if vm.results.isEmpty && !vm.isSearching {
                    NoResultsView(query: vm.query)
                } else {
                    ResultsListView(results: vm.results)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if !vm.query.isEmpty && !vm.isSearching {
                StatusBarView(count: vm.results.count)
            }
        }
        .frame(minWidth: 760, minHeight: 520)
        .background(Color(NSColor.windowBackgroundColor))
    }
}

// MARK: - 搜尋列

struct SearchBarView: View {
    @Binding var query: String
    let isSearching: Bool
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
                .font(.system(size: 17, weight: .medium))

            TextField("搜尋 OneDrive 和 iCloud 的檔案…", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 16))
                .focused($focused)

            if isSearching {
                ProgressView()
                    .scaleEffect(0.65)
                    .frame(width: 18, height: 18)
            } else if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .onAppear { focused = true }
    }
}

// MARK: - 篩選列

struct FilterBarView: View {
    @Binding var sourceFilter: CloudSource?
    @Binding var typeFilter: FileTypeFilter

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                // 來源篩選
                FilterChip("全部", icon: "arrow.triangle.2.circlepath", selected: sourceFilter == nil) {
                    sourceFilter = nil
                }
                FilterChip("OneDrive", icon: "cloud", selected: sourceFilter == .oneDrive) {
                    sourceFilter = (sourceFilter == .oneDrive) ? nil : .oneDrive
                }
                FilterChip("iCloud", icon: "icloud", selected: sourceFilter == .iCloud) {
                    sourceFilter = (sourceFilter == .iCloud) ? nil : .iCloud
                }

                Divider()
                    .frame(height: 18)
                    .padding(.horizontal, 4)

                // 類型篩選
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
    let label: String
    let icon: String
    let selected: Bool
    let action: () -> Void

    init(_ label: String, icon: String, selected: Bool, action: @escaping () -> Void) {
        self.label = label; self.icon = icon; self.selected = selected; self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label(label, systemImage: icon)
                .font(.system(size: 12, weight: .medium))
                .labelStyle(.titleAndIcon)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(selected ? Color.accentColor : Color(NSColor.controlBackgroundColor))
                .foregroundColor(selected ? .white : .primary)
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(selected ? Color.clear : Color(NSColor.separatorColor), lineWidth: 0.5))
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

// MARK: - 單一結果列

struct ResultRowView: View {
    let result: FileResult
    @State private var hovered = false

    var body: some View {
        HStack(spacing: 12) {
            // 檔案圖示
            Image(nsImage: result.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 36, height: 36)

            // 名稱 + 路徑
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

            // 來源 + 日期 + 大小
            VStack(alignment: .trailing, spacing: 3) {
                Label(result.source.rawValue, systemImage: result.source == .oneDrive ? "cloud" : "icloud")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(result.source == .oneDrive ? .blue : Color(red: 0.05, green: 0.55, blue: 0.9))
                    .labelStyle(.titleAndIcon)

                Text(result.dateString)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)

                Text(result.sizeString)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .background(hovered ? Color.accentColor.opacity(0.07) : Color.clear)
        .cornerRadius(6)
        .onHover { hovered = $0 }
        .onTapGesture(count: 2) {
            NSWorkspace.shared.open(result.fileURL)
        }
        .contextMenu {
            Button("開啟") {
                NSWorkspace.shared.open(result.fileURL)
            }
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

// MARK: - 空狀態：等待輸入

struct EmptyPromptView: View {
    let iCloudPath: String?
    let oneDrivePath: String?

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 52))
                .foregroundColor(.secondary.opacity(0.5))

            Text("輸入關鍵字開始搜尋")
                .font(.title3)
                .foregroundColor(.secondary)

            VStack(spacing: 6) {
                ConnectionStatus(
                    icon: "icloud.fill",
                    color: iCloudPath == nil ? .red : Color(red: 0.05, green: 0.55, blue: 0.9),
                    label: iCloudPath == nil ? "找不到 iCloud Drive" : "iCloud Drive 已連接",
                    ok: iCloudPath != nil
                )
                ConnectionStatus(
                    icon: "cloud.fill",
                    color: oneDrivePath == nil ? .orange : .blue,
                    label: oneDrivePath == nil ? "找不到 OneDrive（請先安裝 OneDrive App）" : "OneDrive 已連接",
                    ok: oneDrivePath != nil
                )
            }
        }
    }
}

struct ConnectionStatus: View {
    let icon: String
    let color: Color
    let label: String
    let ok: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundColor(ok ? .green : .red)
            Image(systemName: icon).foregroundColor(color)
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}

// MARK: - 無結果

struct NoResultsView: View {
    let query: String

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "doc.questionmark")
                .font(.system(size: 44))
                .foregroundColor(.secondary.opacity(0.5))
            Text("找不到「\(query)」的相關檔案")
                .font(.headline)
                .foregroundColor(.secondary)
            Text("試試縮短或更換關鍵字，\n或確認 iCloud / OneDrive 已在本機同步。")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
    }
}

// MARK: - 狀態列

struct StatusBarView: View {
    let count: Int

    var body: some View {
        HStack {
            Text(count == 0 ? "無結果" : "共找到 \(count) 個檔案")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 5)
        .background(Color(NSColor.windowBackgroundColor))
    }
}
