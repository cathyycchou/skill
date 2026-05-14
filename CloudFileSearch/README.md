# CloudFileSearch — 雲端檔案搜尋桌面工具

搜尋 OneDrive 和 iCloud Drive 上的簡報、PDF、圖片與文件。

## 功能

- **即時搜尋**：輸入後自動搜尋，300ms debounce
- **雙來源**：同時搜尋 iCloud Drive 和 OneDrive（本機同步資料夾）
- **類型篩選**：全部 / 簡報 / PDF / 圖片 / 文件 / 試算表
- **右鍵選單**：開啟、在 Finder 顯示、複製路徑、複製檔名
- **狀態偵測**：自動偵測雲端路徑，顯示是否已連接
- **連接狀態指示**：啟動時自動顯示 iCloud 和 OneDrive 的連接狀態

## 系統需求

- macOS 13 Ventura 以上（Ventura 以下需調整 iCloud 路徑）
- Xcode 15 以上
- iCloud Drive 需啟用「在我的 Mac 上最佳化儲存空間」或「下載所有內容」
- OneDrive 需安裝 [OneDrive macOS App](https://apps.apple.com/app/onedrive/id823766827) 並登入

---

## 在 Xcode 建立專案步驟

### 1. 建立新專案

1. 開啟 Xcode → File → New → Project
2. 選 **macOS** → **App**
3. 填入：
   - **Product Name**: `CloudFileSearch`
   - **Interface**: SwiftUI
   - **Language**: Swift
   - **Bundle Identifier**: 任意，例如 `com.yourname.cloudfilesearch`
4. 選好儲存位置後按 Create

### 2. 替換原始碼檔案

Xcode 會自動建立 `ContentView.swift` 和 `CloudFileSearchApp.swift`，
將本 repo `CloudFileSearch/` 目錄下的所有 `.swift` 檔案複製進去（取代同名檔案）：

```
CloudFileSearch/
├── CloudFileSearchApp.swift   ← 取代 Xcode 產生的版本
├── ContentView.swift           ← 取代 Xcode 產生的版本
├── SearchViewModel.swift       ← 新增
├── FileResult.swift            ← 新增
└── CloudFileSearch.entitlements
```

在 Xcode 中新增檔案：File → Add Files to "CloudFileSearch"，選 `SearchViewModel.swift` 和 `FileResult.swift`。

### 3. 設定 entitlements

1. 在 Xcode 左側選 **CloudFileSearch**（藍色專案圖示）
2. 選 **Signing & Capabilities** 頁籤
3. 如果有 **App Sandbox** 的勾，**取消勾選**（讓 app 能讀取 iCloud 和 OneDrive 資料夾）
4. 確認 entitlements 設定已套用

### 4. 編譯並執行

按 **Cmd+R** 或點 Run 按鈕，app 視窗就會出現。

---

## 使用說明

1. 在搜尋列輸入關鍵字（檔名的一部分）
2. 結果會自動列出，顯示檔名、路徑、來源、修改日期、大小
3. **篩選列**可限定來源（OneDrive / iCloud）或類型（PDF、簡報…）
4. **雙點**結果列開啟檔案；**右鍵**可選更多操作

### 如果找不到 iCloud 的檔案

iCloud Drive 的「未下載」檔案（帶雲朵圖示的）會被略過。
解決方式：在 Finder 中右鍵該資料夾 → 下載，或在「系統設定 → iCloud Drive」改為「下載所有內容」。

### 如果找不到 OneDrive 的檔案

確認 OneDrive App 已登入，且右上角圖示顯示「已同步」（非僅線上）。

---

## 檔案結構說明

| 檔案 | 說明 |
|------|------|
| `CloudFileSearchApp.swift` | App 入口，設定視窗樣式 |
| `ContentView.swift` | 主介面：搜尋列、篩選列、結果清單、空狀態 |
| `SearchViewModel.swift` | 搜尋邏輯：偵測雲端路徑、執行 `mdfind`、過濾排序 |
| `FileResult.swift` | 資料模型：`FileResult` struct、`FileTypeFilter` enum |
| `CloudFileSearch.entitlements` | 停用 sandbox 以讀取雲端資料夾 |
