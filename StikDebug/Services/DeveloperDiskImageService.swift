//
//  DeveloperDiskImageService.swift
//  StikDebug
//

import Foundation
import CryptoKit

final class DeveloperDiskImageService {
    static let shared = DeveloperDiskImageService()

    private let fileManager: FileManager
    private let session: URLSession

    init(fileManager: FileManager = .default, session: URLSession = .shared) {
        self.fileManager = fileManager
        self.session = session
    }

    func downloadMissingFiles() async throws {
        for item in Self.downloadItems {
            let destinationURL = URL.documentsDirectory.appendingPathComponent(item.relativePath)
            if fileManager.fileExists(atPath: destinationURL.path) {
                if try fileHasExpectedDigest(at: destinationURL, expectedSHA256: item.expectedSHA256) {
                    continue
                }
                try fileManager.removeItem(at: destinationURL)
            }
            try await downloadFile(
                from: item.urlString,
                to: destinationURL,
                expectedSHA256: item.expectedSHA256
            )
        }
    }

    func downloadFile(from urlString: String, to destinationURL: URL, expectedSHA256: String) async throws {
        guard let url = URL(string: urlString),
              url.scheme?.lowercased() == "https" else {
            throw DDIDownloadError.invalidURL(urlString)
        }

        let (temporaryURL, response) = try await session.download(from: url)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw DDIDownloadError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw DDIDownloadError.badStatus(httpResponse.statusCode)
        }
        guard try fileHasExpectedDigest(at: temporaryURL, expectedSHA256: expectedSHA256) else {
            throw DDIDownloadError.integrityCheckFailed
        }

        try fileManager.createDirectory(
            at: destinationURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }
        try fileManager.moveItem(at: temporaryURL, to: destinationURL)
    }

    func redownload(progressHandler: ((Double, String) -> Void)? = nil) async throws {
        let totalStages = Double(Self.downloadItems.count + 1)
        var completedStages = 0.0

        progressHandler?(0.0, "Removing existing DDI files...")
        for item in Self.downloadItems {
            let fileURL = URL.documentsDirectory.appendingPathComponent(item.relativePath)
            if fileManager.fileExists(atPath: fileURL.path) {
                try fileManager.removeItem(at: fileURL)
            }
        }

        completedStages += 1.0
        progressHandler?(completedStages / totalStages, "Starting downloads...")

        for item in Self.downloadItems {
            progressHandler?(completedStages / totalStages, "Downloading \(item.name)...")
            let destinationURL = URL.documentsDirectory.appendingPathComponent(item.relativePath)
            try await downloadFile(
                from: item.urlString,
                to: destinationURL,
                expectedSHA256: item.expectedSHA256
            )
            completedStages += 1.0
            progressHandler?(completedStages / totalStages, "\(item.name) ready")
        }

        progressHandler?(1.0, "DDI download complete.")
    }

    private func fileHasExpectedDigest(at url: URL, expectedSHA256: String) throws -> Bool {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        let digest = SHA256.hash(data: data)
            .map { String(format: "%02x", $0) }
            .joined()
        return digest == expectedSHA256.lowercased()
    }

    private static let ddiRevision = "b122caa4283a389aa521a92de2f2d456db0d3ab0"
    private static let ddiBaseURL = "https://raw.githubusercontent.com/doronz88/DeveloperDiskImage/\(ddiRevision)/PersonalizedImages/Xcode_iOS_DDI_Personalized"
    private static let downloadItems: [DDIDownloadItem] = [
        .init(
            name: "Build Manifest",
            relativePath: "DDI/BuildManifest.plist",
            urlString: "\(ddiBaseURL)/BuildManifest.plist",
            expectedSHA256: "f5e92cf450193c7ddd0ed82212ce2a7a65293a3ae10af3172d0b2172a2226b62"
        ),
        .init(
            name: "Image",
            relativePath: "DDI/Image.dmg",
            urlString: "\(ddiBaseURL)/Image.dmg",
            expectedSHA256: "686d4b4999260edcaa44b71e206c417642c89ae46e3d5ce99b2be5a35912ed6f"
        ),
        .init(
            name: "TrustCache",
            relativePath: "DDI/Image.dmg.trustcache",
            urlString: "\(ddiBaseURL)/Image.dmg.trustcache",
            expectedSHA256: "a7be363b4b36c0f3ea1e43618b6c7f1a2ee626067a68083c4801d833b30ac6ea"
        )
    ]
}

private struct DDIDownloadItem {
    let name: String
    let relativePath: String
    let urlString: String
    let expectedSHA256: String
}

enum DDIDownloadError: LocalizedError {
    case invalidURL(String)
    case invalidResponse
    case badStatus(Int)
    case integrityCheckFailed

    var errorDescription: String? {
        switch self {
        case .invalidURL(let string):
            return "Invalid download URL: \(string)"
        case .invalidResponse:
            return "The DDI server returned an invalid response."
        case .badStatus(let statusCode):
            return "The DDI server returned HTTP \(statusCode)."
        case .integrityCheckFailed:
            return "The downloaded DDI failed its integrity check and was not installed."
        }
    }
}

func redownloadDDI(progressHandler: ((Double, String) -> Void)? = nil) async throws {
    try await DeveloperDiskImageService.shared.redownload(progressHandler: progressHandler)
}
