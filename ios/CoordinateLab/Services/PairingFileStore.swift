import Foundation

enum PairingFileStore {
    enum Status: Equatable {
        case missing
        case ready
        case invalid(String)
    }

    static let fileName = "pairingFile.plist"

    static var protectedURL: URL {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DevicePairing", isDirectory: true)
            .appendingPathComponent(fileName)
    }

    static var iloaderDropURL: URL {
        FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(fileName)
    }

    static func synchronize(fileManager: FileManager = .default) -> Status {
        do {
            if fileManager.fileExists(atPath: iloaderDropURL.path) {
                let sourceData = try Data(contentsOf: iloaderDropURL, options: .mappedIfSafe)
                try validate(sourceData)
                try installProtectedCopy(sourceData, fileManager: fileManager)
                return .ready
            }

            guard fileManager.fileExists(atPath: protectedURL.path) else {
                return .missing
            }

            let protectedData = try Data(contentsOf: protectedURL, options: .mappedIfSafe)
            try validate(protectedData)
            applyProtection(to: protectedURL, fileManager: fileManager)
            return .ready
        } catch {
            return .invalid(error.localizedDescription)
        }
    }

    private static func validate(_ data: Data) throws {
        guard !data.isEmpty else {
            throw PairingFileError.empty
        }

        let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        guard let dictionary = plist as? [String: Any], !dictionary.isEmpty else {
            throw PairingFileError.notDictionary
        }

        guard let publicKey = dictionary["public_key"] as? Data, publicKey.count == 32,
              let privateKey = dictionary["private_key"] as? Data, privateKey.count == 32,
              let identifier = dictionary["identifier"] as? String, !identifier.isEmpty else {
            throw PairingFileError.missingCredentials
        }

        if let alternateKey = dictionary["alt_irk"] as? Data, alternateKey.count != 16 {
            throw PairingFileError.invalidAlternateKey
        }
    }

    private static func installProtectedCopy(_ data: Data, fileManager: FileManager) throws {
        let directory = protectedURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: protectedURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        applyProtection(to: protectedURL, fileManager: fileManager)
    }

    private static func applyProtection(to url: URL, fileManager: FileManager) {
        try? fileManager.setAttributes(
            [
                .posixPermissions: 0o600,
                .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication
            ],
            ofItemAtPath: url.path
        )

        var protectedURL = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? protectedURL.setResourceValues(values)
    }

    private enum PairingFileError: LocalizedError {
        case empty
        case notDictionary
        case missingCredentials
        case invalidAlternateKey

        var errorDescription: String? {
            switch self {
            case .empty:
                "載入的配對檔是空的。"
            case .notDictionary:
                "載入的檔案不是有效的配對 plist。"
            case .missingCredentials:
                "配對檔缺少必要的裝置密鑰或識別碼。"
            case .invalidAlternateKey:
                "配對檔的備用密鑰格式不正確。"
            }
        }
    }
}
