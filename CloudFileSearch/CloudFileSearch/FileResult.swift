import Foundation
import AppKit

enum CloudSource: String, CaseIterable {
    case iCloud = "iCloud"
    case oneDrive = "OneDrive"
}

enum FileTypeFilter: String, CaseIterable {
    case all = "全部"
    case presentation = "簡報"
    case pdf = "PDF"
    case image = "圖片"
    case document = "文件"
    case spreadsheet = "試算表"

    private static let presentationExts = Set(["pptx", "ppt", "key", "odp"])
    private static let pdfExts = Set(["pdf"])
    private static let imageExts = Set(["jpg", "jpeg", "png", "heic", "gif", "webp", "tiff", "bmp", "raw", "dng"])
    private static let documentExts = Set(["docx", "doc", "pages", "rtf", "txt", "odt", "md"])
    private static let spreadsheetExts = Set(["xlsx", "xls", "numbers", "csv"])

    var sfSymbol: String {
        switch self {
        case .all: return "doc"
        case .presentation: return "rectangle.on.rectangle"
        case .pdf: return "doc.richtext"
        case .image: return "photo"
        case .document: return "doc.text"
        case .spreadsheet: return "tablecells"
        }
    }

    static func detect(for ext: String) -> FileTypeFilter {
        let e = ext.lowercased()
        if presentationExts.contains(e) { return .presentation }
        if pdfExts.contains(e) { return .pdf }
        if imageExts.contains(e) { return .image }
        if documentExts.contains(e) { return .document }
        if spreadsheetExts.contains(e) { return .spreadsheet }
        return .all
    }
}

struct FileResult: Identifiable {
    let id = UUID()
    let name: String
    let path: String
    let source: CloudSource
    let detectedType: FileTypeFilter
    let size: Int64
    let modifiedDate: Date

    var sizeString: String {
        ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    var dateString: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "zh-TW")
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: modifiedDate, relativeTo: Date())
    }

    var icon: NSImage {
        NSWorkspace.shared.icon(forFile: path)
    }

    var displayPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let dir = URL(fileURLWithPath: path).deletingLastPathComponent().path
        return dir.replacingOccurrences(of: home, with: "~")
    }

    var fileURL: URL {
        URL(fileURLWithPath: path)
    }
}
