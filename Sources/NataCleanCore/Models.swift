import Foundation

public enum CategoryGroup: String, CaseIterable, Sendable {
    case daily = "Sampah Harian"
    case deepClean = "Deep Clean"

    public var title: String {
        switch self {
        case .daily:
            return L10n.tr("Sampah Harian", "Daily Junk")
        case .deepClean:
            return "Deep Clean"
        }
    }
}

public enum JunkCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case appCaches
    case userLogs
    case trash
    case oldInstallers
    case browserCaches
    case chatAndMediaCaches
    case developerCaches
    case appLeftovers
    case largeFiles
    case systemDeepClean

    public var id: String { rawValue }

    public var group: CategoryGroup {
        switch self {
        case .appCaches, .userLogs, .trash, .oldInstallers:
            return .daily
        case .browserCaches, .chatAndMediaCaches, .developerCaches, .appLeftovers, .largeFiles, .systemDeepClean:
            return .deepClean
        }
    }

    public static var dailyCategories: [JunkCategory] {
        allCases.filter { $0.group == .daily }
    }

    public static var deepCleanCategories: [JunkCategory] {
        allCases.filter { $0.group == .deepClean }
    }

    public var defaultAutoSelect: Bool {
        switch self {
        case .appCaches, .userLogs, .oldInstallers, .browserCaches, .chatAndMediaCaches, .developerCaches:
            return true
        case .trash, .appLeftovers, .largeFiles, .systemDeepClean:
            return false
        }
    }

    public var requiresManualReview: Bool {
        switch self {
        case .appLeftovers, .largeFiles:
            return true
        default:
            return false
        }
    }

    public var requiresAdminPrivilege: Bool {
        self == .systemDeepClean
    }

    public var title: String {
        switch self {
        case .appCaches:
            return L10n.tr("Cache Aplikasi", "App Caches")
        case .userLogs:
            return L10n.tr("Log Pengguna", "User Logs")
        case .trash:
            return L10n.tr("Tempat Sampah", "Trash")
        case .oldInstallers:
            return L10n.tr("Installer Downloads", "Downloaded Installers")
        case .browserCaches:
            return L10n.tr("Cache Browser", "Browser Caches")
        case .chatAndMediaCaches:
            return L10n.tr("Cache Chat & Media", "Chat & Media Caches")
        case .developerCaches:
            return L10n.tr("Sampah Developer", "Developer Junk")
        case .appLeftovers:
            return L10n.tr("Sisa Aplikasi", "App Leftovers")
        case .largeFiles:
            return L10n.tr("File Besar", "Large Files")
        case .systemDeepClean:
            return L10n.tr("Sistem & Snapshot", "System & Snapshots")
        }
    }

    public var systemImage: String {
        switch self {
        case .appCaches:
            return "internaldrive"
        case .userLogs:
            return "doc.text.magnifyingglass"
        case .trash:
            return "trash"
        case .oldInstallers:
            return "arrow.down.circle"
        case .browserCaches:
            return "globe"
        case .chatAndMediaCaches:
            return "bubble.left.and.bubble.right"
        case .developerCaches:
            return "hammer"
        case .appLeftovers:
            return "puzzlepiece.extension"
        case .largeFiles:
            return "doc.badge.ellipsis"
        case .systemDeepClean:
            return "gearshape.2"
        }
    }

    public var descriptionText: String {
        switch self {
        case .appCaches:
            return L10n.tr(
                "File sementara aplikasi di ~/Library/Caches. Aman dibersihkan; aplikasi akan membuatnya ulang bila perlu.",
                "Temporary application files in ~/Library/Caches. Safe to clean; apps will recreate them if needed."
            )
        case .userLogs:
            return L10n.tr(
                "Catatan aktivitas & laporan crash di ~/Library/Logs serta CrashReporter.",
                "Activity logs & crash reports in ~/Library/Logs and CrashReporter."
            )
        case .trash:
            return L10n.tr(
                "Item yang sudah berada di Tempat Sampah (~/.Trash). Pembersihan kategori ini menghapus file secara permanen.",
                "Items already in Trash (~/.Trash). Cleaning this category deletes files permanently."
            )
        case .oldInstallers:
            return L10n.tr(
                "File installer (.dmg, .pkg, .mpkg, .iso, .ipsw, .xip) di ~/Downloads.",
                "Installer files (.dmg, .pkg, .mpkg, .iso, .ipsw, .xip) in ~/Downloads."
            )
        case .browserCaches:
            return L10n.tr(
                "Hanya disk cache & GPU cache Chrome, Safari, Arc, Brave, Edge, Firefox. Cookie, bookmark, dan login tetap aman.",
                "Only disk & GPU caches for Chrome, Safari, Arc, Brave, Edge, and Firefox. Cookies, bookmarks, and logins stay safe."
            )
        case .chatAndMediaCaches:
            return L10n.tr(
                "Cache media & aplikasi berat: WhatsApp, Telegram, Discord, Slack, Spotify, VS Code/Cursor, serta Mail Downloads.",
                "Media & heavy app caches: WhatsApp, Telegram, Discord, Slack, Spotify, VS Code/Cursor, and Mail Downloads."
            )
        case .developerCaches:
            return L10n.tr(
                "Xcode DerivedData & DeviceSupport, Simulator, Homebrew, npm/pnpm/yarn/bun, pip/uv, CocoaPods, SwiftPM, Gradle, Go, Cargo, plus cache AI/LLM (HuggingFace, PyTorch, Whisper, Playwright).",
                "Xcode DerivedData & DeviceSupport, Simulators, Homebrew, npm/pnpm/yarn/bun, pip/uv, CocoaPods, SwiftPM, Gradle, Go, Cargo, plus AI/LLM caches (HuggingFace, PyTorch, Whisper, Playwright)."
            )
        case .appLeftovers:
            return L10n.tr(
                "Folder sisa di ~/Library milik aplikasi yang sudah dihapus. Default tidak tercentang — periksa manual sebelum menghapus.",
                "Leftover folders in ~/Library from removed apps. Unchecked by default — review manually before deleting."
            )
        case .largeFiles:
            return L10n.tr(
                "File berukuran besar di Downloads, Desktop, Documents, dan Movies. Default tidak tercentang untuk review manual.",
                "Large files in Downloads, Desktop, Documents, and Movies. Unchecked by default for manual review."
            )
        case .systemDeepClean:
            return L10n.tr(
                "Cache/log sistem (/Library/Caches, /Library/Logs) dan Time Machine Local Snapshots. Memerlukan password Admin saat dibersihkan.",
                "System caches/logs (/Library/Caches, /Library/Logs) and Time Machine Local Snapshots. Requires Admin password when cleaning."
            )
        }
    }

    public var shortSubtitle: String {
        switch self {
        case .appCaches:
            return "~/Library/Caches"
        case .userLogs:
            return "~/Library/Logs & CrashReporter"
        case .trash:
            return "~/.Trash"
        case .oldInstallers:
            return "~/Downloads"
        case .browserCaches:
            return "Chrome, Safari, Arc, Brave, Edge, Firefox"
        case .chatAndMediaCaches:
            return "WhatsApp, Telegram, Discord, Slack, Spotify"
        case .developerCaches:
            return "Xcode, Homebrew, npm/pip/Cargo, AI/LLM"
        case .appLeftovers:
            return L10n.tr("Sisa aplikasi terhapus di ~/Library", "Removed app leftovers in ~/Library")
        case .largeFiles:
            return "Downloads, Desktop, Documents, Movies"
        case .systemDeepClean:
            return "/Library & Time Machine Snapshots"
        }
    }
}

public enum DeletionMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case moveToTrash
    case permanent

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .moveToTrash:
            return L10n.tr("Pindahkan ke Trash", "Move to Trash")
        case .permanent:
            return L10n.tr("Hapus Permanen", "Delete Permanently")
        }
    }

    public var shortTitle: String {
        switch self {
        case .moveToTrash:
            return L10n.tr("Ke Trash", "To Trash")
        case .permanent:
            return L10n.tr("Permanen", "Permanent")
        }
    }
}

public enum InstallerAgeFilter: Int, CaseIterable, Identifiable, Codable, Sendable {
    case all = 0
    case olderThan7Days = 7
    case olderThan30Days = 30

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .all:
            return L10n.tr("Semua", "All")
        case .olderThan7Days:
            return L10n.tr("> 7 hari", "> 7 days")
        case .olderThan30Days:
            return L10n.tr("> 30 hari", "> 30 days")
        }
    }
}

public enum LargeFileSizeFilter: Int64, CaseIterable, Identifiable, Codable, Sendable {
    case over100MB = 100_000_000
    case over250MB = 250_000_000
    case over500MB = 500_000_000
    case over1GB = 1_000_000_000

    public var id: Int64 { rawValue }

    public var title: String {
        switch self {
        case .over100MB:
            return "> 100 MB"
        case .over250MB:
            return "> 250 MB"
        case .over500MB:
            return "> 500 MB"
        case .over1GB:
            return "> 1 GB"
        }
    }
}

public enum ScannedItemKind: Hashable, Sendable {
    case filesystem
    case timeMachineSnapshot(dateString: String)
}

public struct ScannedItem: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let url: URL
    public let name: String
    public let displayPath: String
    public let category: JunkCategory
    public let sizeBytes: Int64
    public let modifiedDate: Date?
    public let isDirectory: Bool
    public let requiresPermanentDelete: Bool
    public let kind: ScannedItemKind
    public let requiresAdminPrivilege: Bool

    public init(
        id: UUID = UUID(),
        url: URL,
        name: String,
        displayPath: String,
        category: JunkCategory,
        sizeBytes: Int64,
        modifiedDate: Date?,
        isDirectory: Bool,
        requiresPermanentDelete: Bool,
        kind: ScannedItemKind = .filesystem,
        requiresAdminPrivilege: Bool = false
    ) {
        self.id = id
        self.url = url
        self.name = name
        self.displayPath = displayPath
        self.category = category
        self.sizeBytes = sizeBytes
        self.modifiedDate = modifiedDate
        self.isDirectory = isDirectory
        self.requiresPermanentDelete = requiresPermanentDelete
        self.kind = kind
        self.requiresAdminPrivilege = requiresAdminPrivilege
    }
}

public struct CategoryScanResult: Sendable {
    public let category: JunkCategory
    public let items: [ScannedItem]
    public let totalBytes: Int64
    public let permissionDenied: Bool
    public let errorMessage: String?

    public init(
        category: JunkCategory,
        items: [ScannedItem],
        totalBytes: Int64,
        permissionDenied: Bool = false,
        errorMessage: String? = nil
    ) {
        self.category = category
        self.items = items
        self.totalBytes = totalBytes
        self.permissionDenied = permissionDenied
        self.errorMessage = errorMessage
    }

    public static func empty(_ category: JunkCategory) -> CategoryScanResult {
        CategoryScanResult(category: category, items: [], totalBytes: 0)
    }
}

public struct DiskSpaceInfo: Sendable {
    public let totalBytes: Int64
    public let availableBytes: Int64
    public let usedBytes: Int64
    public let usedFraction: Double

    public init(totalBytes: Int64, availableBytes: Int64, usedBytes: Int64, usedFraction: Double) {
        self.totalBytes = totalBytes
        self.availableBytes = availableBytes
        self.usedBytes = usedBytes
        self.usedFraction = usedFraction
    }

    public static let empty = DiskSpaceInfo(totalBytes: 0, availableBytes: 0, usedBytes: 0, usedFraction: 0)
}

public struct CleanItemFailure: Identifiable, Sendable {
    public let id: UUID
    public let itemName: String
    public let path: String
    public let reason: String

    public init(id: UUID = UUID(), itemName: String, path: String, reason: String) {
        self.id = id
        self.itemName = itemName
        self.path = path
        self.reason = reason
    }
}

public struct CleanResult: Sendable {
    public let cleanedCount: Int
    public let freedBytes: Int64
    public let trashedBytes: Int64
    public let mode: DeletionMode
    public let failures: [CleanItemFailure]
    public let timestamp: Date

    public init(
        cleanedCount: Int,
        freedBytes: Int64,
        trashedBytes: Int64 = 0,
        mode: DeletionMode,
        failures: [CleanItemFailure],
        timestamp: Date = Date()
    ) {
        self.cleanedCount = cleanedCount
        self.freedBytes = freedBytes
        self.trashedBytes = trashedBytes
        self.mode = mode
        self.failures = failures
        self.timestamp = timestamp
    }
}

public struct CleanHistoryEntry: Identifiable, Codable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let cleanedCount: Int
    public let freedBytes: Int64
    public let trashedBytes: Int64
    public let mode: DeletionMode
    public let categories: [JunkCategory]

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        cleanedCount: Int,
        freedBytes: Int64,
        trashedBytes: Int64 = 0,
        mode: DeletionMode,
        categories: [JunkCategory]
    ) {
        self.id = id
        self.timestamp = timestamp
        self.cleanedCount = cleanedCount
        self.freedBytes = freedBytes
        self.trashedBytes = trashedBytes
        self.mode = mode
        self.categories = categories
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case timestamp
        case cleanedCount
        case freedBytes
        case trashedBytes
        case mode
        case categories
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.timestamp = try container.decode(Date.self, forKey: .timestamp)
        self.cleanedCount = try container.decode(Int.self, forKey: .cleanedCount)
        self.freedBytes = try container.decode(Int64.self, forKey: .freedBytes)
        self.trashedBytes = try container.decodeIfPresent(Int64.self, forKey: .trashedBytes) ?? 0
        self.mode = try container.decode(DeletionMode.self, forKey: .mode)
        self.categories = try container.decode([JunkCategory].self, forKey: .categories)
    }
}

public struct ScanRoots: Sendable {
    public let homeDirectory: URL
    public let library: URL
    public let appCaches: URL
    public let userLogs: URL
    public let crashReporter: URL
    public let trash: URL
    public let downloads: URL
    public let applicationSupport: URL
    public let savedAppState: URL
    public let httpStorages: URL
    public let preferences: URL
    public let desktop: URL
    public let documents: URL
    public let movies: URL
    public let applicationsDirs: [URL]
    public let systemCaches: URL
    public let systemLogs: URL

    public init(
        homeDirectory: URL,
        appCaches: URL,
        userLogs: URL,
        crashReporter: URL,
        trash: URL,
        downloads: URL
    ) {
        let library = homeDirectory.appendingPathComponent("Library", isDirectory: true)
        self.homeDirectory = homeDirectory
        self.library = library
        self.appCaches = appCaches
        self.userLogs = userLogs
        self.crashReporter = crashReporter
        self.trash = trash
        self.downloads = downloads
        self.applicationSupport = library.appendingPathComponent("Application Support", isDirectory: true)
        self.savedAppState = library.appendingPathComponent("Saved Application State", isDirectory: true)
        self.httpStorages = library.appendingPathComponent("HTTPStorages", isDirectory: true)
        self.preferences = library.appendingPathComponent("Preferences", isDirectory: true)
        self.desktop = homeDirectory.appendingPathComponent("Desktop", isDirectory: true)
        self.documents = homeDirectory.appendingPathComponent("Documents", isDirectory: true)
        self.movies = homeDirectory.appendingPathComponent("Movies", isDirectory: true)
        self.applicationsDirs = [homeDirectory.appendingPathComponent("Applications", isDirectory: true)]
        let systemMock = homeDirectory.appendingPathComponent("SystemMock", isDirectory: true)
        self.systemCaches = systemMock.appendingPathComponent("Library/Caches", isDirectory: true)
        self.systemLogs = systemMock.appendingPathComponent("Library/Logs", isDirectory: true)
    }

    public init(homeDirectory: URL, isLive: Bool = false) {
        let library = homeDirectory.appendingPathComponent("Library", isDirectory: true)
        self.homeDirectory = homeDirectory
        self.library = library
        self.appCaches = library.appendingPathComponent("Caches", isDirectory: true)
        self.userLogs = library.appendingPathComponent("Logs", isDirectory: true)
        self.crashReporter = library
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent("CrashReporter", isDirectory: true)
        self.trash = homeDirectory.appendingPathComponent(".Trash", isDirectory: true)
        self.downloads = homeDirectory.appendingPathComponent("Downloads", isDirectory: true)
        self.applicationSupport = library.appendingPathComponent("Application Support", isDirectory: true)
        self.savedAppState = library.appendingPathComponent("Saved Application State", isDirectory: true)
        self.httpStorages = library.appendingPathComponent("HTTPStorages", isDirectory: true)
        self.preferences = library.appendingPathComponent("Preferences", isDirectory: true)
        self.desktop = homeDirectory.appendingPathComponent("Desktop", isDirectory: true)
        self.documents = homeDirectory.appendingPathComponent("Documents", isDirectory: true)
        self.movies = homeDirectory.appendingPathComponent("Movies", isDirectory: true)
        if isLive {
            self.applicationsDirs = [
                URL(fileURLWithPath: "/Applications", isDirectory: true),
                URL(fileURLWithPath: "/System/Applications", isDirectory: true),
                URL(fileURLWithPath: "/System/Applications/Utilities", isDirectory: true),
                homeDirectory.appendingPathComponent("Applications", isDirectory: true)
            ]
            self.systemCaches = URL(fileURLWithPath: "/Library/Caches", isDirectory: true)
            self.systemLogs = URL(fileURLWithPath: "/Library/Logs", isDirectory: true)
        } else {
            self.applicationsDirs = [homeDirectory.appendingPathComponent("Applications", isDirectory: true)]
            let systemMock = homeDirectory.appendingPathComponent("SystemMock", isDirectory: true)
            self.systemCaches = systemMock.appendingPathComponent("Library/Caches", isDirectory: true)
            self.systemLogs = systemMock.appendingPathComponent("Library/Logs", isDirectory: true)
        }
    }

    public static var live: ScanRoots {
        ScanRoots(homeDirectory: FileManager.default.homeDirectoryForCurrentUser, isLive: true)
    }

    public func allowedRootDirectories(for category: JunkCategory) -> [URL] {
        switch category {
        case .appCaches:
            return [appCaches]
        case .userLogs:
            return [userLogs, crashReporter]
        case .trash:
            return [trash]
        case .oldInstallers:
            return [downloads]
        case .browserCaches:
            return [appCaches, applicationSupport, library.appendingPathComponent("Containers", isDirectory: true)]
        case .chatAndMediaCaches:
            return [appCaches, applicationSupport, library.appendingPathComponent("Containers", isDirectory: true), library.appendingPathComponent("Group Containers", isDirectory: true)]
        case .developerCaches:
            return [
                appCaches,
                library.appendingPathComponent("Developer", isDirectory: true),
                homeDirectory.appendingPathComponent(".npm", isDirectory: true),
                homeDirectory.appendingPathComponent(".bun", isDirectory: true),
                homeDirectory.appendingPathComponent(".gradle", isDirectory: true),
                homeDirectory.appendingPathComponent(".cache", isDirectory: true),
                homeDirectory.appendingPathComponent(".cargo", isDirectory: true)
            ]
        case .appLeftovers:
            return [applicationSupport, savedAppState, httpStorages, preferences]
        case .largeFiles:
            return [downloads, desktop, documents, movies]
        case .systemDeepClean:
            return [systemCaches, systemLogs]
        }
    }

    public func displayPath(for url: URL) -> String {
        let homePath = homeDirectory.standardizedFileURL.path
        let targetPath = url.standardizedFileURL.path
        if targetPath.hasPrefix(homePath) {
            let suffix = targetPath.dropFirst(homePath.count)
            return "~" + suffix
        }
        return targetPath
    }
}

public enum ByteFormatting {
    public static func string(from bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useAll]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: max(0, bytes))
    }
}

public enum AppAppearance: String, CaseIterable, Identifiable, Codable, Sendable {
    case light
    case dark

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    public var displayName: String {
        switch self {
        case .light: return L10n.tr("Terang (Spatial Light)", "Light (Spatial Glass)")
        case .dark: return L10n.tr("Gelap (Spatial Dark)", "Dark (Spatial Glass)")
        }
    }
}
