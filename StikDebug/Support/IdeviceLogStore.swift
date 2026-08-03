//
//  IdeviceLogStore.swift
//  StikDebug
//

import Foundation

enum IdeviceLogStore {
    static var url: URL {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Protected Logs", isDirectory: true)
            .appendingPathComponent("idevice_log.txt")
    }

    @discardableResult
    static func prepareURL(fileManager: FileManager = .default) -> URL {
        let destination = url
        let directory = destination.deletingLastPathComponent()
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let legacyURL = URL.documentsDirectory.appendingPathComponent("idevice_log.txt")
        if fileManager.fileExists(atPath: legacyURL.path) {
            let quarantineURL = directory.appendingPathComponent(
                "idevice_log-before-security-hardening-\(UUID().uuidString).txt"
            )
            do {
                try fileManager.moveItem(at: legacyURL, to: quarantineURL)
                protect(quarantineURL, fileManager: fileManager)
            } catch {
                // A legacy Debug log can contain an RPPairing private key. If
                // it cannot be moved into protected storage, remove the exposed
                // Documents copy instead of continuing to append to it.
                try? fileManager.removeItem(at: legacyURL)
            }
        }

        protect(directory, fileManager: fileManager)
        protect(destination, fileManager: fileManager)
        return destination
    }

    static func protect(_ fileURL: URL = url, fileManager: FileManager = .default) {
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return
        }
        var isDirectory: ObjCBool = false
        fileManager.fileExists(atPath: fileURL.path, isDirectory: &isDirectory)
        try? fileManager.setAttributes(
            [
                .posixPermissions: isDirectory.boolValue ? 0o700 : 0o600,
                .protectionKey: FileProtectionType.complete
            ],
            ofItemAtPath: fileURL.path
        )
        var protectedURL = fileURL
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try? protectedURL.setResourceValues(resourceValues)
    }
}
