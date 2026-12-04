import Foundation
import Observation
import OSLog
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif
import UniformTypeIdentifiers

@Observable @MainActor
final class UserFontManager {
    static let shared = UserFontManager()
    
    var userFontNames: [String] = []
    private var fontURLs: [String: URL] = [:]
    
    private let fileManager = FileManager.default
    private var customFontsDirectory: URL {
        let urls = fileManager.urls(for: .documentDirectory, in: .userDomainMask)
        let customFontsDir = urls[0].appendingPathComponent("CustomFonts")
        if !fileManager.fileExists(atPath: customFontsDir.path) {
            try? fileManager.createDirectory(at: customFontsDir, withIntermediateDirectories: true)
        }
        return customFontsDir
    }
    
    private init() {}
    
    func registerUserFonts() {
        guard let files = try? fileManager.contentsOfDirectory(at: customFontsDirectory, includingPropertiesForKeys: nil) else { return }
        
        var loadedNames: [String] = []
        for fileURL in files {
            if ["ttf", "otf"].contains(fileURL.pathExtension.lowercased()) {
                if let fontName = registerFont(at: fileURL) {
                    loadedNames.append(fontName)
                }
            }
        }
        
        userFontNames = loadedNames.sorted()
    }
    
    @discardableResult
    func deleteFont(named fontName: String) -> Result<Void, Error> {
        guard let url = fontURLs[fontName] else {
            return .failure(CocoaError(.fileNoSuchFile))
        }
        var error: Unmanaged<CFError>?
        let removedRegistration = CTFontManagerUnregisterFontsForURL(url as CFURL, .process, &error)
        let nativeError = error?.takeRetainedValue()
        if !removedRegistration {
            guard let nativeError else { return .failure(CocoaError(.fileWriteUnknown)) }
            let nsError = nativeError as Error as NSError
            guard nsError.domain == kCTFontManagerErrorDomain as String,
                  nsError.code == CTFontManagerError.notRegistered.rawValue else {
                return .failure(nsError)
            }
        }

        do {
            try fileManager.removeItem(at: url)
        } catch {
            // Keep the original URL and list entry until deletion is durable.
            if removedRegistration && registerFont(at: url) == nil {
                return .failure(NSError(domain: "UserFontManager", code: 2, userInfo: [
                    NSLocalizedDescriptionKey: "Gagal memulihkan font sebelumnya.",
                    NSUnderlyingErrorKey: error,
                    NSFilePathErrorKey: url.path
                ]))
            }
            return .failure(error)
        }
        fontURLs.removeValue(forKey: fontName)
        DispatchQueue.main.async {
            self.userFontNames.removeAll { $0 == fontName }
        }
        return .success(())
    }
    
    func importFont(from url: URL) throws -> String {
        // Start accessing security scoped resource if picked from DocumentPicker
        let _ = url.startAccessingSecurityScopedResource()
        defer { url.stopAccessingSecurityScopedResource() }

        let directory = customFontsDirectory
        let destinationURL = directory.appendingPathComponent(url.lastPathComponent)
        let registrationError = NSError(domain: "UserFontManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "Gagal meregistrasi font."])

        // Re-importing the durable file must never remove its own source.
        if url.standardizedFileURL == destinationURL.standardizedFileURL {
            guard let fontName = registerFont(at: destinationURL) else { throw registrationError }
            publishImportedFont(fontName, replacing: [])
            return fontName
        }

        // Validate an unregistered copy before changing the previous file or registration.
        let stagingDirectory = directory.appendingPathComponent(".font-import-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: stagingDirectory, withIntermediateDirectories: false)
        var mayRemoveStaging = true
        defer {
            if mayRemoveStaging { try? fileManager.removeItem(at: stagingDirectory) }
        }
        let stagedURL = stagingDirectory.appendingPathComponent(url.lastPathComponent)
        try fileManager.copyItem(at: url, to: stagedURL)
        guard let provider = CGDataProvider(url: stagedURL as CFURL),
              let font = CGFont(provider),
              font.postScriptName != nil || font.fullName != nil else { throw registrationError }

        let hadPreviousFile = fileManager.fileExists(atPath: destinationURL.path)
        if hadPreviousFile && fileManager.contentsEqual(atPath: stagedURL.path, andPath: destinationURL.path) {
            guard let fontName = registerFont(at: destinationURL) else { throw registrationError }
            publishImportedFont(fontName, replacing: [])
            return fontName
        }
        let previousData = hadPreviousFile ? try Data(contentsOf: destinationURL) : nil
        let previousNames = fontURLs.filter { $0.value == destinationURL }.map(\.key)
        let backupName = ".font-backup-\(UUID().uuidString)"
        let backupURL = directory.appendingPathComponent(backupName)
        var removedPreviousRegistration = false
        if hadPreviousFile {
            var error: Unmanaged<CFError>?
            removedPreviousRegistration = CTFontManagerUnregisterFontsForURL(destinationURL as CFURL, .process, &error)
            if !removedPreviousRegistration {
                guard let nativeError = error?.takeRetainedValue() else { throw registrationError }
                let nsError = nativeError as Error as NSError
                guard nsError.domain == kCTFontManagerErrorDomain as String,
                      nsError.code == CTFontManagerError.notRegistered.rawValue else { throw nsError }
            }
        }

        var installedFile = false
        do {
            // CoreText registrations keep their URL: register only after the file is durable.
            mayRemoveStaging = false
            if hadPreviousFile {
                _ = try fileManager.replaceItemAt(destinationURL, withItemAt: stagedURL, backupItemName: backupName, options: .withoutDeletingBackupItem)
            } else {
                try fileManager.moveItem(at: stagedURL, to: destinationURL)
            }
            installedFile = true
            guard let fontName = registerFont(at: destinationURL) else { throw registrationError }
            mayRemoveStaging = true
            try? fileManager.removeItem(at: backupURL)
            publishImportedFont(fontName, replacing: previousNames)
            return fontName
        } catch {
            let importError = error
            do {
                if let previousData {
                    // A failed replacement can relocate the original; keep every recovery copy
                    // until the original bytes and registration are back at the durable URL.
                    if (try? Data(contentsOf: destinationURL)) != previousData {
                        let reportedOriginal = (importError as NSError).userInfo["NSFileOriginalItemLocationKey"] as? URL
                        let candidates = [backupURL, reportedOriginal, stagedURL].compactMap { $0 }
                        guard let recoveryURL = candidates.first(where: { (try? Data(contentsOf: $0)) == previousData }) else {
                            throw registrationError
                        }
                        if fileManager.fileExists(atPath: destinationURL.path) {
                            _ = try fileManager.replaceItemAt(destinationURL, withItemAt: recoveryURL, backupItemName: nil, options: .usingNewMetadataOnly)
                        } else {
                            try fileManager.moveItem(at: recoveryURL, to: destinationURL)
                        }
                    }
                    if removedPreviousRegistration && registerFont(at: destinationURL) == nil {
                        throw registrationError
                    }
                } else if installedFile {
                    try fileManager.removeItem(at: destinationURL)
                }
                mayRemoveStaging = true
            } catch {
                // Do not clean up a possible recovery copy when rollback itself fails.
                throw NSError(domain: "UserFontManager", code: 2, userInfo: [
                    NSLocalizedDescriptionKey: "Gagal memulihkan font sebelumnya.",
                    NSUnderlyingErrorKey: error,
                    NSFilePathErrorKey: backupURL.path,
                    "UserFontManagerImportError": importError
                ])
            }
            throw importError
        }
    }

    private func publishImportedFont(_ fontName: String, replacing previousNames: [String]) {
        let removedNames = previousNames.filter { $0 != fontName }
        for name in removedNames { fontURLs.removeValue(forKey: name) }
        DispatchQueue.main.async {
            self.userFontNames.removeAll { removedNames.contains($0) }
            if !self.userFontNames.contains(fontName) {
                self.userFontNames.append(fontName)
            }
        }
    }

    private func registerFont(at url: URL) -> String? {
        guard let fontDataProvider = CGDataProvider(url: url as CFURL),
              let font = CGFont(fontDataProvider) else {
            return nil
        }
        
        let postScriptName = font.postScriptName as String?
        let fullName = font.fullName as String?
        
        var error: Unmanaged<CFError>?
        guard let fontName = postScriptName ?? fullName else { return nil }
        if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
            guard let nativeError = error?.takeRetainedValue() else { return nil }
            let nsError = nativeError as Error as NSError
            // A repeat registration of this URL is distinct from a duplicated font name.
            guard nsError.domain == kCTFontManagerErrorDomain as String,
                  nsError.code == CTFontManagerError.alreadyRegistered.rawValue else {
                Logger.app.error("Error registering custom font: \(nsError.localizedDescription, privacy: .public)")
                return nil
            }
        }

        fontURLs[fontName] = url
        return fontName
    }
}
