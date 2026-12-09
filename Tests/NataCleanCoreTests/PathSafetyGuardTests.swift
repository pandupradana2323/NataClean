import Foundation
import Testing
@testable import NataCleanCore

@Suite("PathSafetyGuard Tests")
struct PathSafetyGuardTests {
    private func makeSandbox() throws -> (tempHome: URL, roots: ScanRoots) {
        let tempHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("NataCleanSafetyTests-\(UUID().uuidString)", isDirectory: true)
        let roots = ScanRoots(homeDirectory: tempHome)
        let fm = FileManager.default
        for dir in [
            roots.appCaches,
            roots.userLogs,
            roots.crashReporter,
            roots.trash,
            roots.downloads,
            tempHome.appendingPathComponent("Documents", isDirectory: true)
        ] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return (tempHome, roots)
    }

    private func errorOf(_ result: Result<Void, SafetyError>) -> SafetyError? {
        if case .failure(let error) = result { return error }
        return nil
    }

    private func isSuccess(_ result: Result<Void, SafetyError>) -> Bool {
        if case .success = result { return true }
        return false
    }

    @Test("Rejects system and user protected folders")
    func rejectsSystemAndUserProtectedFolders() throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }

        let systemURL = URL(fileURLWithPath: "/System")
        let appsURL = URL(fileURLWithPath: "/Applications")
        let docsURL = tempHome.appendingPathComponent("Documents")

        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: systemURL, category: .appCaches, roots: roots, excludedPaths: [])) == .systemOrUserFolderProtected)
        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: appsURL, category: .appCaches, roots: roots, excludedPaths: [])) == .systemOrUserFolderProtected)
        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: tempHome, category: .appCaches, roots: roots, excludedPaths: [])) == .systemOrUserFolderProtected)
        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: docsURL, category: .appCaches, roots: roots, excludedPaths: [])) == .systemOrUserFolderProtected)
    }

    @Test("Rejects category root itself")
    func rejectsCategoryRootItself() throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }

        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: roots.appCaches, category: .appCaches, roots: roots, excludedPaths: [])) == .rootDirectoryProtected)
        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: roots.downloads, category: .oldInstallers, roots: roots, excludedPaths: [])) == .rootDirectoryProtected)
    }

    @Test("Rejects symlink escaping root")
    func rejectsSymlinkEscapingRoot() throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }

        let outsideTarget = tempHome.appendingPathComponent("Documents/secret.txt")
        try Data("secret".utf8).write(to: outsideTarget)

        let symlinkInCache = roots.appCaches.appendingPathComponent("escape-link")
        try FileManager.default.createSymbolicLink(at: symlinkInCache, withDestinationURL: outsideTarget)

        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: symlinkInCache, category: .appCaches, roots: roots, excludedPaths: [])) == .symlinkRejected)
    }

    @Test("Rejects protected Apple caches")
    func rejectsProtectedAppleCaches() throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }

        for protected in ["com.apple.bird", "CloudKit", "com.apple.HomeKit", "com.nataclean.app"] {
            let entry = roots.appCaches.appendingPathComponent(protected, isDirectory: true)
            try FileManager.default.createDirectory(at: entry, withIntermediateDirectories: true)
            #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: entry, category: .appCaches, roots: roots, excludedPaths: [])) == .protectedCacheEntry)
        }
    }

    @Test("Rejects excluded path")
    func rejectsExcludedPath() throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }

        let cacheItem = roots.appCaches.appendingPathComponent("com.example.keep", isDirectory: true)
        try FileManager.default.createDirectory(at: cacheItem, withIntermediateDirectories: true)

        let result = PathSafetyGuard.validateDeletion(
            itemURL: cacheItem,
            category: .appCaches,
            roots: roots,
            excludedPaths: [cacheItem.path]
        )
        #expect(errorOf(result) == .excludedByUser)
    }

    @Test("Installer validation allows dmg and rejects pdf or directory")
    func installerValidationAllowsDmgAndRejectsPdfOrDirectory() throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }

        let dmgFile = roots.downloads.appendingPathComponent("AppInstaller.dmg")
        let pdfFile = roots.downloads.appendingPathComponent("Invoice.pdf")
        let folderNamedDmg = roots.downloads.appendingPathComponent("Folder.dmg", isDirectory: true)

        try Data("dmg".utf8).write(to: dmgFile)
        try Data("pdf".utf8).write(to: pdfFile)
        try FileManager.default.createDirectory(at: folderNamedDmg, withIntermediateDirectories: true)

        #expect(isSuccess(PathSafetyGuard.validateDeletion(itemURL: dmgFile, category: .oldInstallers, roots: roots, excludedPaths: [])))
        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: pdfFile, category: .oldInstallers, roots: roots, excludedPaths: [])) == .invalidInstallerFile)
        #expect(errorOf(PathSafetyGuard.validateDeletion(itemURL: folderNamedDmg, category: .oldInstallers, roots: roots, excludedPaths: [])) == .invalidInstallerFile)
    }

    @Test("Allows valid cache, log, and trash items")
    func allowsValidCacheLogAndTrashItems() throws {
        let (tempHome, roots) = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: tempHome) }

        let cacheDir = roots.appCaches.appendingPathComponent("com.example.app", isDirectory: true)
        let logFile = roots.userLogs.appendingPathComponent("example.log")
        let trashFile = roots.trash.appendingPathComponent("deleted.txt")

        try FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        try Data("log".utf8).write(to: logFile)
        try Data("trash".utf8).write(to: trashFile)

        #expect(isSuccess(PathSafetyGuard.validateDeletion(itemURL: cacheDir, category: .appCaches, roots: roots, excludedPaths: [])))
        #expect(isSuccess(PathSafetyGuard.validateDeletion(itemURL: logFile, category: .userLogs, roots: roots, excludedPaths: [])))
        #expect(isSuccess(PathSafetyGuard.validateDeletion(itemURL: trashFile, category: .trash, roots: roots, excludedPaths: [])))
    }
}
