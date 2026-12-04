import Foundation

enum ModRuntime {
    struct Catalog {
        var packs: [ModPack] = []
        var problems: [String] = []
        var looseCount: Int = 0
        var loosePaths: [String] = []
        var models: [String] { packs.flatMap(\.models).sorted() }
        /// Spawnable vehicle model names (vehicles.meta), for the spawner lists.
        var vehicleModels: [String] { packs.flatMap(\.vehicleModels).sorted() }
        /// Add-on ped skin model names (peds.meta), for the player skin switcher.
        var pedModels: [String] { packs.flatMap(\.pedModels).sorted() }
    }
    static func catalog(_ directory: URL, validateResources: Bool = true) -> Catalog {
        var result = Catalog(), names = Set<String>(), vehicleModels = Set<String>(), pedModels = Set<String>()
        let files = ModFiles.scan(directory).filter { $0.isEnabled && $0.url.pathExtension.lowercased() == "rpf" }.sorted { $0.name < $1.name }
        for file in files {
            do {
                let pack = try ModPack(url: file.url, validateResources: validateResources)
                guard names.insert(pack.name).inserted else {
                    result.problems.append(file.name + ": Trùng gói DLC \(pack.name). Chỉ bật một phiên bản của gói này.")
                    continue
                }
                let dupVehicles = vehicleModels.intersection(pack.vehicleModels)
                if !dupVehicles.isEmpty {
                    result.problems.append(file.name + ": Cảnh báo trùng model xe (\(dupVehicles.sorted().joined(separator: ", "))) — vẫn nạp gói.")
                }
                vehicleModels.formUnion(pack.vehicleModels)
                pedModels.formUnion(pack.pedModels)
                result.packs.append(pack)
            } catch let error as ModError {
                if file.url.lastPathComponent.lowercased() == "dlc.rpf" || error.message.contains("Enhanced") || error.message.contains("mã hóa") || error.message.contains("Trùng") {
                    result.problems.append(file.name + ": " + error.localizedDescription)
                }
            } catch {
                if file.url.lastPathComponent.lowercased() == "dlc.rpf" {
                    result.problems.append(file.name + ": " + error.localizedDescription)
                }
            }
        }
        return result
    }

    /// Core engine files that must stay managed by the port; replacing them with PC versions causes crashes.
    private static let protectedManifestPaths: Set<String> = [
        "common/data/dlclist.xml",
        "common/data/gameconfig.xml"
    ]
    /// Never resolve critical engine/UI/archive names by basename alone; require explicit relative path.
    private static let unsafeBasenameTargets: Set<String> = [
        "dlc.rpf", "setup2.xml", "content.xml", "dlclist.xml", "gameconfig.xml",
        "pausemenu.xml", "frontend.xml", "vehicles.rpf", "weapons.rpf", "script.rpf"
    ]

    private static func manifestLookup(_ files: [[Any]]) -> (byLowerPath: [String: Int], uniqueBasename: [String: String]) {
        var byLowerPath: [String: Int] = [:]
        var basenamePaths: [String: [String]] = [:]
        byLowerPath.reserveCapacity(files.count)
        for (idx, entry) in files.enumerated() {
            guard let path = entry.first as? String else { continue }
            let lower = path.lowercased()
            byLowerPath[lower] = idx
            let base = (lower as NSString).lastPathComponent
            if !base.isEmpty { basenamePaths[base, default: []].append(path) }
        }
        var uniqueBasename: [String: String] = [:]
        for (base, list) in basenamePaths where list.count == 1 {
            if !unsafeBasenameTargets.contains(base) && !base.hasSuffix(".rpf") {
                uniqueBasename[base] = list[0]
            }
        }
        return (byLowerPath, uniqueBasename)
    }

    private static func validateLooseOverride(fileURL: URL, targetLower: String, validateRPF: Bool) -> String? {
        if protectedManifestPaths.contains(targetLower) {
            return "Bỏ qua tệp \(fileURL.lastPathComponent) vì \(targetLower) được SUBIN V quản lý tự động (dùng bản PC dễ gây crash)."
        }
        if validateRPF && fileURL.pathExtension.lowercased() == "rpf" {
            do {
                _ = try RPFArchive(url: fileURL)
            } catch {
                return "\(fileURL.lastPathComponent): \(error.localizedDescription) (đã bỏ qua để tránh crash khi vào game)."
            }
        }
        return nil
    }

    private static func resolveLooseOverrides(mods: URL, files: [[Any]], excluding packURLs: Set<URL>, validateRPF: Bool = true) -> (resolved: [(targetPath: String, fileURL: URL)], warnings: [String]) {
        let lookup = manifestLookup(files)
        var resolved: [(String, URL)] = []
        var warnings: [String] = []
        var seenTargets = Set<String>()
        for entry in ModFiles.scan(mods) where entry.isEnabled {
            if packURLs.contains(entry.url.standardizedFileURL) { continue }
            let lower = entry.name.lowercased()
            var targetLower: String?
            if lookup.byLowerPath[lower] != nil {
                targetLower = lower
            } else {
                // Strip leading wrapper folder(s), e.g. mods/MyMod/common/data/handling.meta -> common/data/handling.meta.
                let parts = lower.split(separator: "/")
                if parts.count > 1 {
                    for dropCount in 1..<parts.count {
                        let candidate = parts.dropFirst(dropCount).joined(separator: "/")
                        if lookup.byLowerPath[candidate] != nil {
                            targetLower = candidate
                            break
                        }
                    }
                }
                // Match unique manifest filenames placed flat under mods/, e.g. mods/handling.meta.
                if targetLower == nil, let base = parts.last.map(String.init), let unique = lookup.uniqueBasename[base] {
                    targetLower = unique.lowercased()
                }
            }
            guard let matchedLower = targetLower,
                  let idx = lookup.byLowerPath[matchedLower],
                  let exactPath = files[idx].first as? String else { continue }
            if let warning = validateLooseOverride(fileURL: entry.url, targetLower: matchedLower, validateRPF: validateRPF) {
                warnings.append(warning)
                continue
            }
            guard seenTargets.insert(matchedLower).inserted else { continue }
            resolved.append((exactPath, entry.url))
        }
        return (resolved, warnings)
    }

    static func previewCounts(baseManifest: URL, mods: URL) -> (packs: Int, loose: Int, warnings: [String]) {
        let cat = catalog(mods, validateResources: false)
        let packURLs = Set(cat.packs.map { $0.url.standardizedFileURL })
        guard let data = try? Data(contentsOf: baseManifest),
              let manifest = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let files = manifest["files"] as? [[Any]] else {
            return (cat.packs.count, 0, cat.problems)
        }
        let loose = resolveLooseOverrides(mods: mods, files: files, excluding: packURLs, validateRPF: true)
        return (cat.packs.count, loose.resolved.count, cat.problems + loose.warnings)
    }

    /// Builds baseline dlcList.xml matching the exact x64/dlcPacks present in baseManifest.
    static func defaultDlcList(from baseManifest: URL) -> Data? {
        guard let data = try? Data(contentsOf: baseManifest),
              let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let files = parsed["files"] as? [[Any]] else { return nil }
        var seen = Set<String>()
        var packs: [String] = []
        for entry in files {
            guard let path = entry.first as? String, path.lowercased().hasPrefix("x64/dlcpacks/") else { continue }
            let parts = path.split(separator: "/")
            if parts.count >= 3 {
                let packName = String(parts[2])
                if seen.insert(packName.lowercased()).inserted { packs.append(packName) }
            }
        }
        var xml = "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n<Paths>\n"
        for pack in packs.sorted() {
            xml += "\t<Item>platform:\\dlcPacks\\\(pack)\\</Item>\n"
        }
        xml += "</Paths>\n"
        return Data(xml.utf8)
    }

    private static let liteBetaAssetPaths: [(target: String, name: String, ext: String)] = [
        ("common/data/visualsettings.dat", "visualsettings", "dat"),
        ("common/data/timecycle/w_clear.xml", "w_clear", "xml"),
        ("common/data/timecycle/w_clearing.xml", "w_clearing", "xml"),
        ("common/data/timecycle/w_clouds.xml", "w_clouds", "xml"),
        ("common/data/timecycle/w_extrasunny.xml", "w_extrasunny", "xml"),
        ("common/data/timecycle/w_foggy.xml", "w_foggy", "xml"),
        ("common/data/timecycle/w_overcast.xml", "w_overcast", "xml"),
        ("common/data/timecycle/w_rain.xml", "w_rain", "xml"),
        ("common/data/timecycle/w_smog.xml", "w_smog", "xml"),
        ("common/data/timecycle/w_snow.xml", "w_snow", "xml"),
        ("common/data/timecycle/w_snowlight.xml", "w_snowlight", "xml"),
        ("common/data/timecycle/w_thunder.xml", "w_thunder", "xml"),
        ("common/data/ui/frontend.xml", "frontend", "xml"),
        ("x64/textures/graphics.ytd", "graphics", "ytd"),
        ("x64/data/cdimages/scaleform_minimap.rpf", "scaleform_minimap", "rpf")
    ]

    private static func bundledLiteBetaOverrides(excluding existingLower: Set<String>) -> [(targetPath: String, fileURL: URL)] {
        var result: [(String, URL)] = []
        for item in liteBetaAssetPaths {
            if existingLower.contains(item.target.lowercased()) { continue }
            if let url = Bundle.main.url(forResource: item.name, withExtension: item.ext, subdirectory: "LiteBeta")
                ?? Bundle.main.url(forResource: item.name, withExtension: item.ext) {
                if item.target == "common/data/ui/frontend.xml", GameSettings.shared.minimapTop,
                   let topURL = Self.minimapTopFrontendURL(from: url) {
                    result.append((item.target, topURL))
                } else {
                    result.append((item.target, url))
                }
            }
        }
        return result
    }

    private static func minimapTopFrontendURL(from source: URL) -> URL? {
        guard var text = try? String(contentsOf: source, encoding: .utf8),
              let startRange = text.range(of: "<minimap "),
              let endRange = text.range(of: "</minimap>", range: startRange.upperBound..<text.endIndex) else {
            return nil
        }
        let block = text[startRange.lowerBound..<endRange.upperBound]
        let patchedBlock = block.replacingOccurrences(of: "alignY=\"B\"", with: "alignY=\"T\"")
        text.replaceSubrange(startRange.lowerBound..<endRange.upperBound, with: patchedBlock)
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let outDir = caches.appendingPathComponent("LiteBeta", isDirectory: true)
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        let outURL = outDir.appendingPathComponent("frontend_top.xml")
        do {
            try text.write(to: outURL, atomically: true, encoding: .utf8)
            return outURL
        } catch {
            return nil
        }
    }

    /// Builds a manifest overlay. Original game files and their sizes remain untouched.
    static func prepare(baseManifest: URL, mods: URL, runtime: URL, dlcList: Data) throws -> (URL, Catalog) {
        var catalog = Self.catalog(mods)
        guard var manifest = try JSONSerialization.jsonObject(with: Data(contentsOf: baseManifest)) as? [String: Any],
              var files = manifest["files"] as? [[Any]] else { throw ModError("Manifest gốc không hợp lệ.") }
        var indexByLowerPath = manifestLookup(files).byLowerPath
        let packURLs = Set(catalog.packs.map { $0.url.standardizedFileURL })
        let looseResult = resolveLooseOverrides(mods: mods, files: files, excluding: packURLs, validateRPF: true)
        let userOverridden = Set(looseResult.resolved.map { $0.targetPath.lowercased() })
        let betaOverrides = bundledLiteBetaOverrides(excluding: userOverridden)
        let looseOverrides = looseResult.resolved + betaOverrides
        catalog.problems.append(contentsOf: looseResult.warnings)
        catalog.looseCount = looseOverrides.count
        catalog.loosePaths = looseOverrides.map(\.targetPath)
        guard !catalog.packs.isEmpty || !looseOverrides.isEmpty else { return (baseManifest, catalog) }
        try FileManager.default.createDirectory(at: runtime, withIntermediateDirectories: true)
        var overrides: [String: String] = [:]
        func add(_ path: String, file: URL) throws {
            let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            if let index = indexByLowerPath[path.lowercased()], let original = files[index].first as? String {
                // Preserve indices used by preloader/cache and by the engine.
                files[index][1] = size; overrides[original] = file.path
            } else {
                indexByLowerPath[path.lowercased()] = files.count
                files.append([path, size, 0]); overrides[path] = file.path
            }
        }
        for (path, file) in looseOverrides {
            try add(path, file: file)
        }
        if !catalog.packs.isEmpty {
            guard var xml = String(data: dlcList, encoding: .utf8),
                  xml.range(of: "</Paths>", options: .caseInsensitive) != nil else { throw ModError("Thiếu danh sách DLC gốc hợp lệ.") }
            if xml.hasPrefix("\u{FEFF}") { xml.removeFirst() }
            for pack in catalog.packs {
                let prefix = "x64/dlcPacks/" + pack.name + "/"
                try add(prefix + "dlc.rpf", file: pack.url)
                for (name, entry) in [("setup2.xml", pack.setup2Entry), ("content.xml", pack.contentEntry)] {
                    let target = runtime.appendingPathComponent(pack.name + "-" + name)
                    try pack.archive.metadata(entry).write(to: target, options: .atomic)
                    try add(prefix + name, file: target)
                }
                // This engine mounts DLC through platform:\dlcPacks, not update/x64/dlcpacks.
                let path = "platform:\\dlcPacks\\" + pack.name + "\\"
                if !xml.lowercased().contains(path.lowercased()) {
                    if let range = xml.range(of: "</Paths>", options: .caseInsensitive) {
                        xml.replaceSubrange(range, with: "\t<Item>" + path + "</Item>\n" + xml[range])
                    }
                }
            }
            let list = runtime.appendingPathComponent("dlcList.xml")
            try Data(xml.utf8).write(to: list, options: .atomic)
            try add("common/data/dlcList.xml", file: list)
        }
        manifest["files"] = files; manifest["_mugoatOverrides"] = overrides
        let output = runtime.appendingPathComponent("manifest.json")
        try JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys]).write(to: output, options: .atomic)
        return (output, catalog)
    }

    static func importPack(_ source: URL, into mods: URL) throws -> ModPack {
        let pack = try ModPack(url: source), directory = mods.appendingPathComponent(pack.name)
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let temporary = directory.appendingPathComponent("import-" + UUID().uuidString + ".rpf")
        let target = directory.appendingPathComponent("dlc.rpf")
        try fm.copyItem(at: source, to: temporary)
        defer { try? fm.removeItem(at: temporary) }
        if fm.fileExists(atPath: target.path) { _ = try fm.replaceItemAt(target, withItemAt: temporary) }
        else { try fm.moveItem(at: temporary, to: target) }
        return try ModPack(url: target)
    }
}
