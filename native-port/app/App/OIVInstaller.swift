import Foundation

/// Installs OpenIV (`.oiv`) packages cleanly into `SUBIN V/mods`.
/// Parses `assembly.xml` when present to resolve `<archive>` + `<add>` targets and mounts `.rpf`, `.meta`/`.xml`, and `.ini` presets.
enum OIVInstaller {
    struct Report {
        var packageName: String
        var dlcCount = 0
        var overrideCount = 0
        var iniCount = 0
        var warnings: [String] = []

        var totalInstalled: Int { dlcCount + overrideCount + iniCount }
    }

    private final class AssemblyParser: NSObject, XMLParserDelegate {
        struct AddItem {
            let archivePath: String
            let source: String
            let destination: String
        }
        var packageName = ""
        var items: [AddItem] = []

        private var archiveStack: [String] = []
        private var currentElement = ""
        private var currentSource = ""
        private var currentText = ""

        static func parse(_ data: Data) -> (name: String, items: [AddItem])? {
            let delegate = AssemblyParser()
            let parser = XMLParser(data: data)
            parser.shouldResolveExternalEntities = false
            parser.delegate = delegate
            guard parser.parse() else { return nil }
            return (delegate.packageName, delegate.items)
        }

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            let lower = elementName.lowercased()
            currentElement = lower
            currentText = ""
            if lower == "archive" {
                let rawPath = (attributes["path"] ?? "").replacingOccurrences(of: "\\", with: "/")
                archiveStack.append(rawPath)
            } else if lower == "add" || lower == "replace" {
                currentSource = (attributes["source"] ?? "").replacingOccurrences(of: "\\", with: "/")
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            currentText += string
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
            let lower = elementName.lowercased()
            let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
            if lower == "name", packageName.isEmpty, !trimmed.isEmpty {
                packageName = trimmed
            } else if (lower == "add" || lower == "replace"), !currentSource.isEmpty {
                let dest = trimmed.replacingOccurrences(of: "\\", with: "/")
                let archive = archiveStack.joined(separator: "/")
                items.append(AddItem(archivePath: archive, source: currentSource, destination: dest))
                currentSource = ""
            } else if lower == "archive", !archiveStack.isEmpty {
                archiveStack.removeLast()
            }
            currentElement = ""
            currentText = ""
        }
    }

    static func install(archiveURL: URL, into modsDir: URL) throws -> Report {
        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appendingPathComponent("subin-oiv-" + UUID().uuidString)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }

        let extracted = gi_extract_archive(archiveURL.path, staging.path)
        guard extracted > 0 else {
            throw ModError("Không thể giải nén gói .oiv: \(archiveURL.lastPathComponent)")
        }

        let fallbackSlug = sanitizeSlug(archiveURL.deletingPathExtension().lastPathComponent)
        var report = Report(packageName: fallbackSlug)

        let assemblyURL = staging.appendingPathComponent("assembly.xml")
        let contentRoot = fm.fileExists(atPath: staging.appendingPathComponent("content").path)
            ? staging.appendingPathComponent("content")
            : staging

        var handledSources = Set<URL>()
        if let xmlData = try? Data(contentsOf: assemblyURL), let parsed = AssemblyParser.parse(xmlData) {
            if !parsed.name.isEmpty { report.packageName = sanitizeSlug(parsed.name) }
            let pkgDir = modsDir.appendingPathComponent(report.packageName)

            for item in parsed.items {
                let cleanSource = item.source.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                let candidates = [
                    contentRoot.appendingPathComponent(cleanSource),
                    staging.appendingPathComponent(cleanSource)
                ]
                guard let src = candidates.first(where: { fm.fileExists(atPath: $0.path) }) else { continue }
                handledSources.insert(src.standardizedFileURL)

                let ext = src.pathExtension.lowercased()
                let archLower = item.archivePath.lowercased()
                let destName = item.destination.isEmpty ? src.lastPathComponent : item.destination
                let destLower = destName.lowercased()

                if ext == "rpf", (destLower.hasSuffix("dlc.rpf") || destLower == "dlc.rpf") {
                    do {
                        _ = try ModRuntime.importPack(src, into: modsDir)
                        report.dlcCount += 1
                    } catch {
                        report.warnings.append("\(src.lastPathComponent): \(error.localizedDescription)")
                    }
                } else if ext == "ini" {
                    let target = modsDir.appendingPathComponent(src.lastPathComponent)
                    try copyReplacing(from: src, to: target)
                    report.iniCount += 1
                } else if ModFiles.modExtensions.contains(ext) {
                    let relPath = normalizeTargetPath(archive: archLower, dest: destName)
                    let baseLower = (relPath as NSString).lastPathComponent.lowercased()
                    if baseLower == "dlclist.xml" || baseLower == "gameconfig.xml" {
                        report.warnings.append("\(src.lastPathComponent): bỏ qua tệp cấu hình PC (\(baseLower)) vì SUBIN V tự động quản lý để tránh crash")
                        continue
                    }
                    let target = pkgDir.appendingPathComponent(relPath)
                    try copyReplacing(from: src, to: target)
                    report.overrideCount += 1
                }
            }
        }

        // Sweep any remaining valid mod files inside content/ that assembly.xml didn't map explicitly.
        if let enumerator = fm.enumerator(at: staging, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
            let pkgDir = modsDir.appendingPathComponent(report.packageName)
            for case let file as URL in enumerator {
                guard (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
                if handledSources.contains(file.standardizedFileURL) { continue }
                let ext = file.pathExtension.lowercased()
                guard ModFiles.modExtensions.contains(ext) else { continue }
                let fileLower = file.lastPathComponent.lowercased()
                if fileLower == "assembly.xml" || fileLower == "dlclist.xml" || fileLower == "gameconfig.xml" { continue }

                if ext == "rpf" {
                    if let _ = try? ModRuntime.importPack(file, into: modsDir) {
                        report.dlcCount += 1
                        continue
                    }
                }
                if ext == "ini" {
                    let target = modsDir.appendingPathComponent(file.lastPathComponent)
                    try copyReplacing(from: file, to: target)
                    report.iniCount += 1
                    continue
                }
                let rel = relativePath(of: file, under: contentRoot) ?? relativePath(of: file, under: staging) ?? file.lastPathComponent
                let target = pkgDir.appendingPathComponent(rel)
                try copyReplacing(from: file, to: target)
                report.overrideCount += 1
            }
        }
        return report
    }

    private static func sanitizeSlug(_ raw: String) -> String {
        let lower = raw.lowercased()
        let cleaned = lower.map { ch -> Character in
            (ch.isLetter || ch.isNumber || ch == "_" || ch == "-") ? ch : "_"
        }
        let s = String(cleaned).trimmingCharacters(in: CharacterSet(charactersIn: "_-"))
        return s.isEmpty ? "oiv_mod" : String(s.prefix(48))
    }

    private static func normalizeTargetPath(archive: String, dest: String) -> String {
        var parts: [String] = []
        let cleanArch = archive
            .replacingOccurrences(of: "update/update.rpf/", with: "")
            .replacingOccurrences(of: "update/update.rpf", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if !cleanArch.isEmpty { parts.append(cleanArch) }
        let cleanDest = dest.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if !cleanDest.isEmpty { parts.append(cleanDest) }
        return parts.joined(separator: "/")
    }

    private static func relativePath(of url: URL, under root: URL) -> String? {
        let rootComps = root.standardizedFileURL.pathComponents
        let fileComps = url.standardizedFileURL.pathComponents
        guard fileComps.count > rootComps.count, Array(fileComps.prefix(rootComps.count)) == rootComps else { return nil }
        return fileComps.dropFirst(rootComps.count).joined(separator: "/")
    }

    private static func copyReplacing(from src: URL, to dst: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? fm.removeItem(at: dst)
        try fm.copyItem(at: src, to: dst)
    }
}
