import Foundation

public struct UpdateCheckResult: Sendable, Equatable {
    public let currentVersion: String
    public let latestVersion: String
    public let isUpdateAvailable: Bool
    public let releaseURL: URL
    public let dmgDownloadURL: URL?
    public let releaseNotes: String?
    public let publishedAt: String?

    public init(
        currentVersion: String,
        latestVersion: String,
        isUpdateAvailable: Bool,
        releaseURL: URL,
        dmgDownloadURL: URL?,
        releaseNotes: String?,
        publishedAt: String?
    ) {
        self.currentVersion = currentVersion
        self.latestVersion = latestVersion
        self.isUpdateAvailable = isUpdateAvailable
        self.releaseURL = releaseURL
        self.dmgDownloadURL = dmgDownloadURL
        self.releaseNotes = releaseNotes
        self.publishedAt = publishedAt
    }
}

public enum UpdateCheckerError: Error, LocalizedError, Equatable, Sendable {
    case invalidResponse
    case httpError(Int)
    case malformedReleaseData

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return L10n.tr(
                "Respons server pembaruan tidak valid.",
                "Invalid update server response."
            )
        case .httpError(let code):
            return L10n.tr(
                "Gagal memeriksa pembaruan (HTTP \(code)).",
                "Failed to check for updates (HTTP \(code))."
            )
        case .malformedReleaseData:
            return L10n.tr(
                "Format informasi rilis GitHub tidak dapat dibaca.",
                "Unable to parse GitHub release metadata."
            )
        }
    }
}

public enum UpdateCheckerService {
    public static let latestReleaseAPIURL = URL(string: "https://api.github.com/repos/pandupradana2323/NataClean/releases/latest")!

    private struct GitHubReleaseResponse: Decodable {
        struct Asset: Decodable {
            let name: String
            let browser_download_url: String
        }

        let tag_name: String
        let html_url: String
        let body: String?
        let published_at: String?
        let assets: [Asset]?
    }

    public static func installedVersion(bundle: Bundle = .main) -> String {
        if let raw = bundle.infoDictionary?["CFBundleShortVersionString"] as? String {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        return AppVersion.current
    }

    public static func normalizedVersion(_ version: String) -> String {
        var trimmed = version.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            trimmed = String(trimmed.dropFirst())
        }
        return trimmed
    }

    public static func compareVersions(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let leftNormalized = normalizedVersion(lhs)
        let rightNormalized = normalizedVersion(rhs)

        let leftParts = leftNormalized.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let rightParts = rightNormalized.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)

        let leftNumbers = leftParts.first.map(parseNumericSegments) ?? [0]
        let rightNumbers = rightParts.first.map(parseNumericSegments) ?? [0]

        let maxCount = max(leftNumbers.count, rightNumbers.count)
        for index in 0..<maxCount {
            let lVal = index < leftNumbers.count ? leftNumbers[index] : 0
            let rVal = index < rightNumbers.count ? rightNumbers[index] : 0
            if lVal < rVal { return .orderedAscending }
            if lVal > rVal { return .orderedDescending }
        }

        let leftPreRelease = leftParts.count > 1 ? String(leftParts[1]) : nil
        let rightPreRelease = rightParts.count > 1 ? String(rightParts[1]) : nil

        switch (leftPreRelease, rightPreRelease) {
        case (nil, nil):
            return .orderedSame
        case (nil, .some):
            return .orderedDescending
        case (.some, nil):
            return .orderedAscending
        case (.some(let lPre), .some(let rPre)):
            return lPre.localizedStandardCompare(rPre)
        }
    }

    public static func parseRelease(data: Data, currentVersion: String) -> Result<UpdateCheckResult, Error> {
        guard let decoded = try? JSONDecoder().decode(GitHubReleaseResponse.self, from: data),
              let releaseURL = URL(string: decoded.html_url) else {
            return .failure(UpdateCheckerError.malformedReleaseData)
        }

        let latestVersion = normalizedVersion(decoded.tag_name)
        let currentClean = normalizedVersion(currentVersion)
        guard !latestVersion.isEmpty else {
            return .failure(UpdateCheckerError.malformedReleaseData)
        }

        let dmgAssets = (decoded.assets ?? []).filter { $0.name.lowercased().hasSuffix(".dmg") }
        let preferredAsset = dmgAssets.first { $0.name.lowercased().contains("universal") } ?? dmgAssets.first
        let dmgURL = preferredAsset.flatMap { URL(string: $0.browser_download_url) }

        let updateAvailable = compareVersions(currentClean, latestVersion) == .orderedAscending
        return .success(
            UpdateCheckResult(
                currentVersion: currentClean,
                latestVersion: latestVersion,
                isUpdateAvailable: updateAvailable,
                releaseURL: releaseURL,
                dmgDownloadURL: dmgURL,
                releaseNotes: decoded.body?.trimmingCharacters(in: .whitespacesAndNewlines),
                publishedAt: decoded.published_at
            )
        )
    }

    public static func checkLatestRelease(
        currentVersion: String? = nil,
        session: URLSession = .shared
    ) async -> Result<UpdateCheckResult, Error> {
        let installed = currentVersion ?? installedVersion()
        var request = URLRequest(url: latestReleaseAPIURL)
        request.timeoutInterval = 10
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("NataClean/\(normalizedVersion(installed))", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                return .failure(UpdateCheckerError.invalidResponse)
            }
            guard (200...299).contains(httpResponse.statusCode) else {
                return .failure(UpdateCheckerError.httpError(httpResponse.statusCode))
            }
            return parseRelease(data: data, currentVersion: installed)
        } catch {
            return .failure(error)
        }
    }

    private static func parseNumericSegments(_ slice: Substring) -> [Int] {
        slice.split(separator: ".").map { segment in
            let digits = segment.prefix(while: { $0 >= "0" && $0 <= "9" })
            return Int(digits) ?? 0
        }
    }
}
