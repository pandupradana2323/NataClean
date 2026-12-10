import Foundation

public enum SafetyError: Error, LocalizedError, Equatable, Sendable {
    case symlinkRejected
    case outsideAllowedRoot
    case rootDirectoryProtected
    case systemOrUserFolderProtected
    case protectedCacheEntry
    case invalidInstallerFile
    case excludedByUser
    case sensitiveBrowserDataProtected
    case protectedApplicationOrSystemEntry
    case directoryNotAllowedForLargeFile
    case invalidSnapshotIdentifier
    case protectedAppBundle
    case containsExcludedItem

    public var errorDescription: String? {
        switch self {
        case .symlinkRejected:
            return L10n.tr(
                "Symlink tidak diizinkan untuk dihapus demi keamanan.",
                "Symlinks are not allowed to be deleted for safety."
            )
        case .outsideAllowedRoot:
            return L10n.tr(
                "Lokasi file berada di luar direktori yang diizinkan.",
                "File location is outside the allowed directories."
            )
        case .rootDirectoryProtected:
            return L10n.tr(
                "Direktori induk kategori tidak boleh dihapus.",
                "Category root directory cannot be deleted."
            )
        case .systemOrUserFolderProtected:
            return L10n.tr(
                "Folder sistem atau folder pribadi pengguna dilindungi.",
                "System or personal user folders are protected."
            )
        case .protectedCacheEntry:
            return L10n.tr(
                "Cache sistem Apple/iCloud atau NataClean dilindungi.",
                "Apple/iCloud or NataClean system caches are protected."
            )
        case .invalidInstallerFile:
            return L10n.tr(
                "File bukan installer yang diizinkan.",
                "File is not an allowed installer."
            )
        case .excludedByUser:
            return L10n.tr(
                "Item berada dalam daftar pengecualian pengguna.",
                "Item is in the user exclusion list."
            )
        case .sensitiveBrowserDataProtected:
            return L10n.tr(
                "Data profil browser (Cookie, Login, Bookmark, History) dilindungi.",
                "Browser profile data (Cookies, Login, Bookmarks, History) is protected."
            )
        case .protectedApplicationOrSystemEntry:
            return L10n.tr(
                "Entri aplikasi atau sistem penting dilindungi.",
                "Important application or system entries are protected."
            )
        case .directoryNotAllowedForLargeFile:
            return L10n.tr(
                "Folder atau bundle aplikasi tidak boleh dihapus melalui kategori File Besar.",
                "Folders or app bundles cannot be deleted through the Large Files category."
            )
        case .invalidSnapshotIdentifier:
            return L10n.tr(
                "Identifier snapshot Time Machine tidak valid.",
                "Invalid Time Machine snapshot identifier."
            )
        case .protectedAppBundle:
            return L10n.tr(
                "Aplikasi sistem Apple atau NataClean sendiri dilindungi.",
                "Apple system apps and NataClean itself are protected."
            )
        case .containsExcludedItem:
            return L10n.tr(
                "Folder ini berisi file atau subfolder dalam daftar pengecualian sehingga dilewati demi keamanan.",
                "This folder contains a file or subfolder in the exclusion list, so it was skipped for safety."
            )
        }
    }
}

public enum RelatedFileKind: String, CaseIterable, Codable, Sendable {
    case appBundle = "Aplikasi"
    case applicationSupport = "Application Support"
    case caches = "Cache"
    case preferences = "Preferences"
    case containers = "Container"
    case savedState = "Saved State"
    case httpStorages = "HTTPStorages"
    case logs = "Logs"
    case webKit = "WebKit"
    case launchAgents = "LaunchAgent"

    public var title: String {
        switch self {
        case .appBundle:
            return L10n.tr("Aplikasi", "Application")
        case .caches:
            return L10n.tr("Cache", "Caches")
        default:
            return rawValue
        }
    }
}

public enum PathSafetyGuard {
    public static let protectedCacheIdentifiers: [String] = [
        "com.apple.HomeKit",
        "CloudKit",
        "com.apple.bird",
        "com.apple.nsurlsessiond",
        "FamilyCircle",
        "com.apple.accountsd",
        "com.apple.iCloudHelper",
        "com.apple.icloud",
        "com.apple.security",
        "com.apple.keychain",
        "com.nataclean.app"
    ]

    public static let dedicatedCacheFolderNames: Set<String> = [
        "google",
        "bravesoftware",
        "microsoft edge",
        "firefox",
        "company.thebrowser.browser",
        "com.apple.safari",
        "com.spotify.client",
        "ru.keepcoder.telegram",
        "homebrew",
        "cocoapods",
        "org.swift.swiftpm",
        "pip",
        "uv",
        "pnpm",
        "yarn",
        "go-build",
        "ms-playwright"
    ]

    public static let protectedLeftoverExactNames: Set<String> = [
        "apple",
        "clouddocs",
        "crashreporter",
        "mobilesync",
        "addressbook",
        "dock",
        "knowledge",
        "metadata",
        "callhistory",
        "syncservices",
        "icloud",
        "coredata",
        "fileprovider",
        "biome",
        "assistant",
        "nataclean",
        "com.nataclean.app",
        "google",
        "microsoft",
        "adobe",
        "jetbrains",
        "homebrew",
        "pip",
        "uv",
        "npm",
        "yarn",
        "pnpm",
        "docker",
        "orbstack",
        "code",
        "cursor",
        "antigravity",
        "1password",
        "bitwarden",
        "raycast"
    ]

    public static let protectedSystemEntryNames: Set<String> = [
        "cloudkit",
        "desktop pictures"
    ]

    public static let allowedInstallerExtensions: Set<String> = [
        "dmg", "pkg", "mpkg", "iso", "ipsw", "xip"
    ]

    private static let sensitiveBrowserComponents: Set<String> = [
        "cookies",
        "login data",
        "bookmarks",
        "history",
        "web data",
        "local storage",
        "preferences",
        "extensions"
    ]

    public static func canonicalPath(_ url: URL) -> String {
        url.resolvingSymlinksInPath().standardizedFileURL.path
    }

    public static func canonicalParentAndLeaf(_ url: URL) -> String {
        let parent = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        return parent.appendingPathComponent(url.lastPathComponent).standardizedFileURL.path
    }

    public static func normalizeExclusionPath(_ path: String) -> String {
        let expanded = (path as NSString).expandingTildeInPath
        return URL(fileURLWithPath: expanded).resolvingSymlinksInPath().standardizedFileURL.path
    }

    public static func isSymbolicLink(_ url: URL) -> Bool {
        if let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey]),
           values.isSymbolicLink == true {
            return true
        }
        var statBuf = stat()
        if lstat(url.path, &statBuf) == 0 {
            return (statBuf.st_mode & S_IFMT) == S_IFLNK
        }
        return false
    }

    public static func isProtectedCacheEntry(name: String) -> Bool {
        let lowerName = name.lowercased()
        for identifier in protectedCacheIdentifiers {
            let lowerId = identifier.lowercased()
            if lowerName == lowerId || lowerName.hasPrefix(lowerId + ".") || lowerName.contains(lowerId) {
                return true
            }
        }
        return false
    }

    public static func isProtectedLeftoverEntry(name: String) -> Bool {
        let lower = name.lowercased()
        if lower.hasPrefix("com.apple.") || lower.hasPrefix("group.com.apple.") {
            return true
        }
        let stem: String
        if lower.hasSuffix(".savedstate") {
            stem = String(lower.dropLast(".savedstate".count))
        } else if lower.hasSuffix(".plist") {
            stem = String(lower.dropLast(".plist".count))
        } else {
            stem = lower
        }
        if protectedLeftoverExactNames.contains(lower) || protectedLeftoverExactNames.contains(stem) {
            return true
        }
        for protected in protectedLeftoverExactNames where protected.count >= 4 {
            if stem == "com.\(protected)" || stem.hasPrefix("com.\(protected).") {
                return true
            }
        }
        return false
    }

    public static func isAllowedInstallerFile(url: URL) -> Bool {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            return false
        }
        if let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]),
           values.isDirectory == true {
            return false
        }
        let ext = url.pathExtension.lowercased()
        return allowedInstallerExtensions.contains(ext)
    }

    public static func isExcluded(url: URL, excludedPaths: Set<String>) -> Bool {
        guard !excludedPaths.isEmpty else { return false }
        let normalizedExclusions = Set(excludedPaths.map { normalizeExclusionPath($0) })
        let targetCanonical = canonicalPath(url)
        let targetParentLeaf = canonicalParentAndLeaf(url)

        for excluded in normalizedExclusions {
            if targetCanonical == excluded || targetParentLeaf == excluded {
                return true
            }
            if targetCanonical.hasPrefix(excluded + "/") || targetParentLeaf.hasPrefix(excluded + "/") {
                return true
            }
        }
        return false
    }

    public static func containsExcludedDescendant(url: URL, excludedPaths: Set<String>) -> Bool {
        guard !excludedPaths.isEmpty else { return false }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            return false
        }

        let dirCanonical = canonicalPath(url)
        let dirParentLeaf = canonicalParentAndLeaf(url)

        for raw in excludedPaths {
            let expanded = (raw as NSString).expandingTildeInPath
            let rawURL = URL(fileURLWithPath: expanded)
            let normalized = normalizeExclusionPath(raw)
            let parentLeaf = canonicalParentAndLeaf(rawURL)

            if normalized.hasPrefix(dirCanonical + "/")
                || normalized.hasPrefix(dirParentLeaf + "/")
                || parentLeaf.hasPrefix(dirCanonical + "/")
                || parentLeaf.hasPrefix(dirParentLeaf + "/") {
                return true
            }
        }
        return false
    }

    public static func approvedBrowserCacheRoots(roots: ScanRoots) -> [URL] {
        [
            roots.appCaches.appendingPathComponent("Google", isDirectory: true),
            roots.appCaches.appendingPathComponent("BraveSoftware", isDirectory: true),
            roots.appCaches.appendingPathComponent("Microsoft Edge", isDirectory: true),
            roots.appCaches.appendingPathComponent("Firefox", isDirectory: true),
            roots.appCaches.appendingPathComponent("company.thebrowser.Browser", isDirectory: true),
            roots.appCaches.appendingPathComponent("com.apple.Safari", isDirectory: true),
            roots.library.appendingPathComponent("Containers/com.apple.Safari/Data/Library/Caches", isDirectory: true)
        ]
    }

    public static func browserProfileBaseDirs(roots: ScanRoots) -> [(label: String, url: URL)] {
        [
            ("Chrome", roots.applicationSupport.appendingPathComponent("Google/Chrome", isDirectory: true)),
            ("Arc", roots.applicationSupport.appendingPathComponent("Arc/User Data", isDirectory: true)),
            ("Brave", roots.applicationSupport.appendingPathComponent("BraveSoftware/Brave-Browser", isDirectory: true)),
            ("Edge", roots.applicationSupport.appendingPathComponent("Microsoft Edge", isDirectory: true))
        ]
    }

    public static let chromiumCacheSubpaths: [String] = [
        "Cache",
        "Code Cache",
        "GPUCache",
        "GrShaderCache",
        "ShaderCache",
        "Service Worker/CacheStorage"
    ]

    public static func isApprovedBrowserCachePath(_ candidatePath: String, roots: ScanRoots) -> Bool {
        let components = URL(fileURLWithPath: candidatePath).pathComponents.map { $0.lowercased() }
        for comp in components {
            if sensitiveBrowserComponents.contains(comp) {
                return false
            }
        }

        let cacheRoots = approvedBrowserCacheRoots(roots: roots).map { canonicalPath($0) }
        if cacheRoots.contains(where: { root in
            candidatePath == root || candidatePath.hasPrefix(root + "/")
        }) {
            return true
        }

        for (_, baseDir) in browserProfileBaseDirs(roots: roots) {
            let baseCanonical = canonicalPath(baseDir)
            if candidatePath.hasPrefix(baseCanonical + "/") {
                let rel = String(candidatePath.dropFirst(baseCanonical.count + 1))
                let parts = rel.split(separator: "/").map(String.init)
                if parts.count >= 2 {
                    let profileName = parts[0]
                    if profileName == "Default" || profileName.hasPrefix("Profile ") {
                        let subRel = parts.dropFirst().joined(separator: "/")
                        if chromiumCacheSubpaths.contains(where: { subRel == $0 || subRel.hasPrefix($0 + "/") }) {
                            return true
                        }
                    }
                }
            }
        }

        let firefoxProfiles = canonicalPath(roots.applicationSupport.appendingPathComponent("Firefox/Profiles", isDirectory: true))
        if candidatePath.hasPrefix(firefoxProfiles + "/") {
            let rel = String(candidatePath.dropFirst(firefoxProfiles.count + 1))
            let parts = rel.split(separator: "/").map(String.init)
            if parts.count >= 2 && parts[1] == "cache2" {
                return true
            }
        }

        return false
    }

    public static func approvedChatAndMediaCacheRoots(roots: ScanRoots) -> [(label: String, url: URL)] {
        [
            ("WhatsApp — Caches", roots.library.appendingPathComponent("Containers/net.whatsapp.WhatsApp/Data/Library/Caches", isDirectory: true)),
            ("WhatsApp — Group Caches", roots.library.appendingPathComponent("Group Containers/group.net.whatsapp.WhatsApp.shared/Library/Caches", isDirectory: true)),
            ("Telegram — Container Caches", roots.library.appendingPathComponent("Containers/ru.keepcoder.Telegram/Data/Library/Caches", isDirectory: true)),
            ("Telegram — Caches", roots.appCaches.appendingPathComponent("ru.keepcoder.Telegram", isDirectory: true)),
            ("Discord — Cache", roots.applicationSupport.appendingPathComponent("discord/Cache", isDirectory: true)),
            ("Discord — Code Cache", roots.applicationSupport.appendingPathComponent("discord/Code Cache", isDirectory: true)),
            ("Discord — GPUCache", roots.applicationSupport.appendingPathComponent("discord/GPUCache", isDirectory: true)),
            ("Slack — Cache", roots.applicationSupport.appendingPathComponent("Slack/Cache", isDirectory: true)),
            ("Slack — Code Cache", roots.applicationSupport.appendingPathComponent("Slack/Code Cache", isDirectory: true)),
            ("Slack — GPUCache", roots.applicationSupport.appendingPathComponent("Slack/GPUCache", isDirectory: true)),
            ("Slack — Service Worker", roots.applicationSupport.appendingPathComponent("Slack/Service Worker/CacheStorage", isDirectory: true)),
            ("Slack — Container Caches", roots.library.appendingPathComponent("Containers/com.tinyspeck.slackmacgap/Data/Library/Caches", isDirectory: true)),
            ("Spotify — PersistentCache", roots.applicationSupport.appendingPathComponent("Spotify/PersistentCache", isDirectory: true)),
            ("Spotify — Caches", roots.appCaches.appendingPathComponent("com.spotify.client", isDirectory: true)),
            ("VS Code — Cache", roots.applicationSupport.appendingPathComponent("Code/Cache", isDirectory: true)),
            ("VS Code — CachedData", roots.applicationSupport.appendingPathComponent("Code/CachedData", isDirectory: true)),
            ("VS Code — CachedExtensionVSIXs", roots.applicationSupport.appendingPathComponent("Code/CachedExtensionVSIXs", isDirectory: true)),
            ("VS Code — GPUCache", roots.applicationSupport.appendingPathComponent("Code/GPUCache", isDirectory: true)),
            ("Cursor — Cache", roots.applicationSupport.appendingPathComponent("Cursor/Cache", isDirectory: true)),
            ("Cursor — CachedData", roots.applicationSupport.appendingPathComponent("Cursor/CachedData", isDirectory: true)),
            ("Cursor — CachedExtensionVSIXs", roots.applicationSupport.appendingPathComponent("Cursor/CachedExtensionVSIXs", isDirectory: true)),
            ("Cursor — GPUCache", roots.applicationSupport.appendingPathComponent("Cursor/GPUCache", isDirectory: true)),
            ("Apple Mail — Mail Downloads", roots.library.appendingPathComponent("Containers/com.apple.mail/Data/Library/Mail Downloads", isDirectory: true))
        ]
    }

    public static func approvedDeveloperCacheParentDirs(roots: ScanRoots) -> [(prefix: String, url: URL)] {
        [
            ("Xcode DerivedData", roots.library.appendingPathComponent("Developer/Xcode/DerivedData", isDirectory: true)),
            ("Xcode iOS DeviceSupport", roots.library.appendingPathComponent("Developer/Xcode/iOS DeviceSupport", isDirectory: true)),
            ("CoreSimulator Caches", roots.library.appendingPathComponent("Developer/CoreSimulator/Caches", isDirectory: true)),
            ("HuggingFace Models", roots.homeDirectory.appendingPathComponent(".cache/huggingface/hub", isDirectory: true))
        ]
    }

    public static func approvedDeveloperCacheExactPaths(roots: ScanRoots) -> [(label: String, url: URL)] {
        [
            ("Homebrew Cache", roots.appCaches.appendingPathComponent("Homebrew", isDirectory: true)),
            ("npm Cache (_cacache)", roots.homeDirectory.appendingPathComponent(".npm/_cacache", isDirectory: true)),
            ("pnpm Cache", roots.appCaches.appendingPathComponent("pnpm", isDirectory: true)),
            ("Yarn Cache", roots.appCaches.appendingPathComponent("Yarn", isDirectory: true)),
            ("Bun Cache", roots.homeDirectory.appendingPathComponent(".bun/install/cache", isDirectory: true)),
            ("pip Cache", roots.appCaches.appendingPathComponent("pip", isDirectory: true)),
            ("uv Cache", roots.appCaches.appendingPathComponent("uv", isDirectory: true)),
            ("CocoaPods Cache", roots.appCaches.appendingPathComponent("CocoaPods", isDirectory: true)),
            ("SwiftPM Cache", roots.appCaches.appendingPathComponent("org.swift.swiftpm", isDirectory: true)),
            ("Gradle Caches", roots.homeDirectory.appendingPathComponent(".gradle/caches", isDirectory: true)),
            ("Go Build Cache", roots.appCaches.appendingPathComponent("go-build", isDirectory: true)),
            ("PyTorch Cache", roots.homeDirectory.appendingPathComponent(".cache/torch", isDirectory: true)),
            ("Whisper Cache", roots.homeDirectory.appendingPathComponent(".cache/whisper", isDirectory: true)),
            ("Playwright Browsers", roots.appCaches.appendingPathComponent("ms-playwright", isDirectory: true)),
            ("Puppeteer Cache", roots.homeDirectory.appendingPathComponent(".cache/puppeteer", isDirectory: true)),
            ("Cargo Registry Cache", roots.homeDirectory.appendingPathComponent(".cargo/registry/cache", isDirectory: true))
        ]
    }

    public static func isValidSnapshotDateString(_ dateString: String) -> Bool {
        guard dateString.count == 17 else { return false }
        let chars = Array(dateString)
        for (idx, ch) in chars.enumerated() {
            if idx == 4 || idx == 7 || idx == 10 {
                if ch != "-" { return false }
            } else if ch < "0" || ch > "9" {
                return false
            }
        }
        return true
    }

    public static func validateDeletion(
        itemURL: URL,
        category: JunkCategory,
        roots: ScanRoots,
        excludedPaths: Set<String>
    ) -> Result<Void, SafetyError> {
        if isSymbolicLink(itemURL) {
            return .failure(.symlinkRejected)
        }

        let itemCanonical = canonicalParentAndLeaf(itemURL)
        let homeCanonical = canonicalPath(roots.homeDirectory)

        let forbiddenPaths: Set<String> = [
            "/",
            "/System",
            "/Library",
            "/Applications",
            "/Users",
            homeCanonical,
            homeCanonical + "/Desktop",
            homeCanonical + "/Documents",
            homeCanonical + "/Pictures",
            homeCanonical + "/Movies",
            homeCanonical + "/Music",
            homeCanonical + "/Library"
        ]
        if forbiddenPaths.contains(itemCanonical) {
            return .failure(.systemOrUserFolderProtected)
        }

        if isExcluded(url: itemURL, excludedPaths: excludedPaths) {
            return .failure(.excludedByUser)
        }

        if containsExcludedDescendant(url: itemURL, excludedPaths: excludedPaths) {
            return .failure(.containsExcludedItem)
        }

        switch category {
        case .appCaches, .userLogs, .trash, .oldInstallers:
            let allowedRoots = roots.allowedRootDirectories(for: category).map { canonicalPath($0) }
            if allowedRoots.contains(itemCanonical) {
                return .failure(.rootDirectoryProtected)
            }
            guard allowedRoots.contains(where: { itemCanonical.hasPrefix($0 + "/") }) else {
                return .failure(.outsideAllowedRoot)
            }
            if category == .appCaches && isProtectedCacheEntry(name: itemURL.lastPathComponent) {
                return .failure(.protectedCacheEntry)
            }
            if category == .oldInstallers && !isAllowedInstallerFile(url: itemURL) {
                return .failure(.invalidInstallerFile)
            }
            return .success(())

        case .browserCaches:
            let components = URL(fileURLWithPath: itemCanonical).pathComponents.map { $0.lowercased() }
            if components.contains(where: { sensitiveBrowserComponents.contains($0) }) {
                return .failure(.sensitiveBrowserDataProtected)
            }
            guard isApprovedBrowserCachePath(itemCanonical, roots: roots) else {
                return .failure(.outsideAllowedRoot)
            }
            return .success(())

        case .chatAndMediaCaches:
            let approvedRoots = approvedChatAndMediaCacheRoots(roots: roots).map { canonicalPath($0.url) }
            guard approvedRoots.contains(where: { root in
                itemCanonical == root || itemCanonical.hasPrefix(root + "/")
            }) else {
                return .failure(.outsideAllowedRoot)
            }
            return .success(())

        case .developerCaches:
            let archivesCanonical = canonicalPath(roots.library.appendingPathComponent("Developer/Xcode/Archives", isDirectory: true))
            if itemCanonical == archivesCanonical || itemCanonical.hasPrefix(archivesCanonical + "/") {
                return .failure(.outsideAllowedRoot)
            }
            let parentDirs = approvedDeveloperCacheParentDirs(roots: roots).map { canonicalPath($0.url) }
            if parentDirs.contains(itemCanonical) {
                return .failure(.rootDirectoryProtected)
            }
            let insideParent = parentDirs.contains(where: { itemCanonical.hasPrefix($0 + "/") })
            let exactDirs = approvedDeveloperCacheExactPaths(roots: roots).map { canonicalPath($0.url) }
            let matchesExact = exactDirs.contains(where: { root in
                itemCanonical == root || itemCanonical.hasPrefix(root + "/")
            })
            guard insideParent || matchesExact else {
                return .failure(.outsideAllowedRoot)
            }
            return .success(())

        case .appLeftovers:
            let allowedRoots = roots.allowedRootDirectories(for: .appLeftovers).map { canonicalPath($0) }
            if allowedRoots.contains(itemCanonical) {
                return .failure(.rootDirectoryProtected)
            }
            guard allowedRoots.contains(where: { itemCanonical.hasPrefix($0 + "/") }) else {
                return .failure(.outsideAllowedRoot)
            }
            if isProtectedLeftoverEntry(name: itemURL.lastPathComponent) {
                return .failure(.protectedApplicationOrSystemEntry)
            }
            return .success(())

        case .largeFiles:
            let allowedRoots = roots.allowedRootDirectories(for: .largeFiles).map { canonicalPath($0) }
            if allowedRoots.contains(itemCanonical) {
                return .failure(.rootDirectoryProtected)
            }
            guard allowedRoots.contains(where: { itemCanonical.hasPrefix($0 + "/") }) else {
                return .failure(.outsideAllowedRoot)
            }
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: itemURL.path, isDirectory: &isDir), isDir.boolValue {
                return .failure(.directoryNotAllowedForLargeFile)
            }
            if let values = try? itemURL.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .isRegularFileKey]) {
                if values.isDirectory == true || values.isPackage == true {
                    return .failure(.directoryNotAllowedForLargeFile)
                }
            }
            return .success(())

        case .systemDeepClean:
            let allowedRoots = roots.allowedRootDirectories(for: .systemDeepClean).map { canonicalPath($0) }
            if allowedRoots.contains(itemCanonical) {
                return .failure(.rootDirectoryProtected)
            }
            guard allowedRoots.contains(where: { itemCanonical.hasPrefix($0 + "/") }) else {
                return .failure(.outsideAllowedRoot)
            }
            let lowerName = itemURL.lastPathComponent.lowercased()
            if lowerName.hasPrefix("com.apple.") || protectedSystemEntryNames.contains(lowerName) {
                return .failure(.protectedApplicationOrSystemEntry)
            }
            return .success(())
        }
    }

    public static func validateAppUninstallFile(
        url: URL,
        kind: RelatedFileKind,
        roots: ScanRoots,
        excludedPaths: Set<String> = []
    ) -> Result<Void, SafetyError> {
        if isSymbolicLink(url) {
            return .failure(.symlinkRejected)
        }
        if isExcluded(url: url, excludedPaths: excludedPaths) {
            return .failure(.excludedByUser)
        }
        if containsExcludedDescendant(url: url, excludedPaths: excludedPaths) {
            return .failure(.containsExcludedItem)
        }

        let itemCanonical = canonicalParentAndLeaf(url)
        if itemCanonical.hasPrefix("/System/") || itemCanonical == "/System" || itemCanonical == "/" {
            return .failure(.protectedAppBundle)
        }

        let leafLower = url.lastPathComponent.lowercased()
        if leafLower == "nataclean.app" || leafLower.hasPrefix("com.apple.") || leafLower.hasPrefix("com.nataclean.app") {
            return .failure(.protectedAppBundle)
        }

        switch kind {
        case .appBundle:
            guard url.pathExtension.lowercased() == "app" else {
                return .failure(.outsideAllowedRoot)
            }
            let allowedAppParents = roots.applicationsDirs
                .map { canonicalPath($0) }
                .filter { !$0.hasPrefix("/System") }
            if allowedAppParents.contains(itemCanonical) {
                return .failure(.rootDirectoryProtected)
            }
            let parentCanonical = canonicalPath(url.deletingLastPathComponent())
            guard allowedAppParents.contains(parentCanonical) else {
                return .failure(.outsideAllowedRoot)
            }
            return .success(())

        case .applicationSupport:
            return validateStrictChild(itemCanonical, of: roots.applicationSupport)
        case .caches:
            return validateStrictChild(itemCanonical, of: roots.appCaches)
        case .preferences:
            return validateStrictChild(itemCanonical, of: roots.preferences)
        case .containers:
            return validateStrictChild(itemCanonical, of: roots.library.appendingPathComponent("Containers", isDirectory: true))
        case .savedState:
            return validateStrictChild(itemCanonical, of: roots.savedAppState)
        case .httpStorages:
            return validateStrictChild(itemCanonical, of: roots.httpStorages)
        case .logs:
            return validateStrictChild(itemCanonical, of: roots.userLogs)
        case .webKit:
            return validateStrictChild(itemCanonical, of: roots.library.appendingPathComponent("WebKit", isDirectory: true))
        case .launchAgents:
            return validateStrictChild(itemCanonical, of: roots.library.appendingPathComponent("LaunchAgents", isDirectory: true))
        }
    }

    private static func validateStrictChild(_ itemCanonical: String, of root: URL) -> Result<Void, SafetyError> {
        let rootCanonical = canonicalPath(root)
        if itemCanonical == rootCanonical {
            return .failure(.rootDirectoryProtected)
        }
        guard itemCanonical.hasPrefix(rootCanonical + "/") else {
            return .failure(.outsideAllowedRoot)
        }
        return .success(())
    }

    public static func validateDuplicateDeletion(
        url: URL,
        allowedRoots: [URL],
        roots: ScanRoots,
        excludedPaths: Set<String>
    ) -> Result<Void, SafetyError> {
        if isSymbolicLink(url) {
            return .failure(.symlinkRejected)
        }
        if isExcluded(url: url, excludedPaths: excludedPaths) {
            return .failure(.excludedByUser)
        }

        let itemCanonical = canonicalParentAndLeaf(url)
        if itemCanonical.hasPrefix("/System/") || itemCanonical.hasPrefix("/Library/") || itemCanonical.hasPrefix("/Applications/") {
            return .failure(.systemOrUserFolderProtected)
        }

        let allowedCanonicalRoots = allowedRoots.map { canonicalPath($0) }
        if allowedCanonicalRoots.contains(itemCanonical) {
            return .failure(.rootDirectoryProtected)
        }
        guard allowedCanonicalRoots.contains(where: { itemCanonical.hasPrefix($0 + "/") }) else {
            return .failure(.outsideAllowedRoot)
        }

        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            return .failure(.directoryNotAllowedForLargeFile)
        }
        if let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]),
           values.isDirectory == true || values.isPackage == true {
            return .failure(.directoryNotAllowedForLargeFile)
        }

        return .success(())
    }

    public static func validateDevArtifactDeletion(
        url: URL,
        kind: DevArtifactKind,
        allowedProjectRoots: [URL],
        roots: ScanRoots,
        excludedPaths: Set<String>
    ) -> Result<Void, SafetyError> {
        if isSymbolicLink(url) {
            return .failure(.symlinkRejected)
        }
        if isExcluded(url: url, excludedPaths: excludedPaths) {
            return .failure(.excludedByUser)
        }
        if containsExcludedDescendant(url: url, excludedPaths: excludedPaths) {
            return .failure(.containsExcludedItem)
        }

        let itemCanonical = canonicalParentAndLeaf(url)
        let homeCanonical = canonicalPath(roots.homeDirectory)

        let forbiddenPaths: Set<String> = [
            "/",
            "/System",
            "/Library",
            "/Applications",
            "/Users",
            homeCanonical,
            homeCanonical + "/Desktop",
            homeCanonical + "/Documents",
            homeCanonical + "/Pictures",
            homeCanonical + "/Movies",
            homeCanonical + "/Music",
            homeCanonical + "/Library"
        ]
        if forbiddenPaths.contains(itemCanonical) {
            return .failure(.systemOrUserFolderProtected)
        }
        if itemCanonical.hasPrefix("/System/") || itemCanonical.hasPrefix("/Library/") || itemCanonical.hasPrefix("/Applications/") {
            return .failure(.systemOrUserFolderProtected)
        }

        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            return .failure(.outsideAllowedRoot)
        }

        switch kind {
        case .projectArtifact(let artifactKind):
            guard artifactKind.directoryNames.contains(url.lastPathComponent) else {
                return .failure(.outsideAllowedRoot)
            }
            let allowedCanonicals = allowedProjectRoots.map { canonicalPath($0) }
            if allowedCanonicals.contains(itemCanonical) {
                return .failure(.rootDirectoryProtected)
            }
            guard allowedCanonicals.contains(where: { itemCanonical.hasPrefix($0 + "/") }) else {
                return .failure(.outsideAllowedRoot)
            }
            let parentURL = url.deletingLastPathComponent()
            let hasMarker = artifactKind.siblingMarkers.contains { marker in
                fm.fileExists(atPath: parentURL.appendingPathComponent(marker).path)
            }
            guard hasMarker else {
                return .failure(.outsideAllowedRoot)
            }
            return .success(())

        case .iosBackup:
            let backupRoot = roots.applicationSupport.appendingPathComponent("MobileSync/Backup", isDirectory: true)
            let backupRootCanonical = canonicalPath(backupRoot)
            if itemCanonical == backupRootCanonical {
                return .failure(.rootDirectoryProtected)
            }
            let parentCanonical = canonicalPath(url.deletingLastPathComponent())
            guard parentCanonical == backupRootCanonical else {
                return .failure(.outsideAllowedRoot)
            }
            return .success(())
        }
    }
}
