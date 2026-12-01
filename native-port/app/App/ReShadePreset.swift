import Foundation

enum ReShadeBuiltIn: String, CaseIterable, Codable {
    case off
    case naturalVision
    case quantV
    case vividPro
    case roseNeon
    case custom

    var title: String {
        switch self {
        case .off: return L10n.text("Tắt (Màu gốc GTA V)")
        case .naturalVision: return L10n.text("NaturalVision Style (Trong & Thật)")
        case .quantV: return L10n.text("QuantV / NVE Cinematic (Bloom + ACES)")
        case .vividPro: return L10n.text("Vivid 4K Sharpen (Rực rỡ & Sắc nét)")
        case .roseNeon: return L10n.text("SUBIN Rose Noir (Neon Đêm)")
        case .custom: return L10n.text("Tùy chỉnh / File .ini PC")
        }
    }

    var subtitle: String {
        switch self {
        case .off: return L10n.text("Không dùng bộ lọc màu ReShade; giữ nguyên chất ảnh gốc.")
        case .naturalVision: return L10n.text("Cân bằng nắng ấm, bầu trời xanh sâu, tương phản tự nhiên.")
        case .quantV: return L10n.text("Tông phim ACES, ánh đèn Bloom dịu, tăng vibrance & chi tiết.")
        case .vividPro: return L10n.text("Đẩy mạnh độ nét LumaSharpen và màu sắc sống động ban ngày.")
        case .roseNeon: return L10n.text("Tăng tương phản S-curve, viền vignette nhẹ, nổi bật đèn neon ban đêm.")
        case .custom: return L10n.text("Dùng thông số từ tệp .ini PC hoặc các thanh kéo bên dưới.")
        }
    }

    static var selectablePresets: [ReShadeBuiltIn] {
        [.off, .naturalVision, .quantV, .vividPro, .roseNeon]
    }
}

struct ReShadeConfig: Codable, Equatable {
    var preset: ReShadeBuiltIn = .off
    var activeININame: String? = nil
    var exposure: Float = 0.0        // -1.0 .. 1.0
    var contrast: Float = 1.0        //  0.6 .. 1.6
    var saturation: Float = 1.0      //  0.2 .. 1.8
    var vibrance: Float = 0.0        // -0.5 .. 1.2
    var curves: Float = 0.0          //  0.0 .. 1.0
    var bloom: Float = 0.0           //  0.0 .. 1.0
    var sharpen: Float = 0.0         //  0.0 .. 1.5
    var vignette: Float = 0.0        //  0.0 .. 1.0
    var warmth: Float = 0.0          // -0.8 .. 0.8
    var tint: Float = 0.0            // -0.8 .. 0.8
    var filmic: Float = 0.0          //  0.0 .. 1.0

    var isEnabled: Bool { preset != .off }

    static func builtIn(_ kind: ReShadeBuiltIn) -> ReShadeConfig {
        switch kind {
        case .off:
            return ReShadeConfig(preset: .off)
        case .naturalVision:
            return ReShadeConfig(
                preset: .naturalVision,
                exposure: 0.06, contrast: 1.09, saturation: 1.08, vibrance: 0.24,
                curves: 0.25, bloom: 0.14, sharpen: 0.42, vignette: 0.12,
                warmth: 0.12, tint: 0.02, filmic: 0.22
            )
        case .quantV:
            return ReShadeConfig(
                preset: .quantV,
                exposure: 0.04, contrast: 1.15, saturation: 1.12, vibrance: 0.32,
                curves: 0.42, bloom: 0.34, sharpen: 0.48, vignette: 0.26,
                warmth: 0.08, tint: 0.0, filmic: 0.55
            )
        case .vividPro:
            return ReShadeConfig(
                preset: .vividPro,
                exposure: 0.08, contrast: 1.11, saturation: 1.18, vibrance: 0.40,
                curves: 0.22, bloom: 0.10, sharpen: 0.72, vignette: 0.06,
                warmth: 0.05, tint: 0.0, filmic: 0.12
            )
        case .roseNeon:
            return ReShadeConfig(
                preset: .roseNeon,
                exposure: 0.02, contrast: 1.16, saturation: 1.16, vibrance: 0.38,
                curves: 0.48, bloom: 0.42, sharpen: 0.45, vignette: 0.32,
                warmth: -0.06, tint: 0.16, filmic: 0.45
            )
        case .custom:
            var cfg = builtIn(.naturalVision)
            cfg.preset = .custom
            return cfg
        }
    }

    func toUniforms() -> PGReShadeUniforms {
        PGReShadeUniforms(
            enabled: isEnabled ? 1 : 0,
            exposure: exposure,
            contrast: contrast,
            saturation: saturation,
            vibrance: vibrance,
            curves: curves,
            bloom: bloom,
            sharpen: sharpen,
            vignette: vignette,
            warmth: warmth,
            tint: tint,
            filmic: filmic
        )
    }
}

enum ReShadeINIParser {
    /// Parses a standard Windows/PC ReShade preset `.ini` file into SUBIN V's live Metal ReShade uniforms.
    static func parse(url: URL, name: String) -> ReShadeConfig? {
        guard let text = (try? String(contentsOf: url, encoding: .utf8)) ?? (try? String(contentsOf: url, encoding: .isoLatin1)) else {
            return nil
        }
        var cfg = ReShadeConfig(preset: .custom, activeININame: name)
        var currentSection = ""
        var activeTechniques = Set<String>()
        var hasTechniqueList = false
        var parsedAnySetting = false

        func floatTuple(_ raw: String) -> [Float] {
            raw.split(separator: ",").compactMap { Float($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        }

        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix(";") || line.hasPrefix("#") || line.hasPrefix("//") { continue }
            if line.hasPrefix("[") && line.hasSuffix("]") {
                currentSection = String(line.dropFirst().dropLast()).lowercased()
                continue
            }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = String(line[..<eq]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let val = String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            let nums = floatTuple(val)

            if key == "techniques" || key == "techniquesorting" {
                if key == "techniques" {
                    hasTechniqueList = true
                    for item in val.split(separator: ",") {
                        let base = item.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        activeTechniques.insert(base)
                        if let at = base.firstIndex(of: "@") {
                            activeTechniques.insert(String(base[..<at]))
                        }
                    }
                }
                continue
            }

            let sectionActive = !hasTechniqueList || activeTechniques.contains { currentSection.contains($0.replacingOccurrences(of: ".fx", with: "")) }
            if !sectionActive && !currentSection.isEmpty { continue }

            // Map common PC ReShade shader parameters (LumaSharpen, CAS, Vibrance, Curves, Bloom, Tonemap, Levels, Colourfulness, DPX, Vignette).
            switch key {
            case "vibrance":
                if let v = nums.first { cfg.vibrance = max(-0.5, min(1.2, cfg.vibrance + v * 0.85)); parsedAnySetting = true }
            case "colourfulness", "colorfulness":
                if let v = nums.first { cfg.vibrance = max(-0.5, min(1.2, cfg.vibrance + v * 0.65)); parsedAnySetting = true }
            case "saturation":
                if let v = nums.first { cfg.saturation = max(0.2, min(1.8, currentSection.contains("tonemap") ? 1.0 + v * 0.45 : v)); parsedAnySetting = true }
            case "contrast", "curves_contrast", "contrast_amount":
                if let v = nums.first {
                    let mapped: Float = currentSection.contains("curve") ? (1.0 + v * 0.35) : (v < 0.7 ? 1.0 + v * 0.4 : v)
                    cfg.contrast = max(0.6, min(1.6, mapped))
                    if currentSection.contains("curve") { cfg.curves = max(cfg.curves, min(1.0, abs(v) * 0.8)) }
                    parsedAnySetting = true
                }
            case "exposure":
                if let v = nums.first { cfg.exposure = max(-1.0, min(1.0, v * 0.35)); parsedAnySetting = true }
            case "gamma":
                if let v = nums.first, v > 0.2, v < 3.0 {
                    cfg.exposure = max(-1.0, min(1.0, cfg.exposure + (v - 1.0) * 0.22))
                    parsedAnySetting = true
                }
            case "sharp_strength", "sharpstrength", "sharpening", "contrast_adaption", "sharpen":
                if let v = nums.first {
                    let scaled = v > 1.5 ? v * 0.45 : v * 0.75
                    cfg.sharpen = max(cfg.sharpen, min(1.5, max(0.0, scaled)))
                    parsedAnySetting = true
                }
            case "bloomintensity", "ibloommix", "bloom_intensity", "fbloomintensity", "intensity", "al_intensity":
                if currentSection.contains("bloom") || currentSection.contains("ambientlight") || currentSection.contains("hdr") {
                    if let v = nums.first {
                        let scaled = v > 1.2 ? min(1.0, v * 0.15) : min(1.0, max(0.0, v * 0.55))
                        cfg.bloom = max(cfg.bloom, scaled)
                        parsedAnySetting = true
                    }
                }
            case "hdrpower", "radius2":
                if currentSection.contains("hdr") || currentSection.contains("bloom") {
                    cfg.bloom = max(cfg.bloom, 0.22); parsedAnySetting = true
                }
            case "amount", "strength", "ratio":
                if currentSection.contains("vignette") {
                    if let v = nums.first { cfg.vignette = max(0.0, min(1.0, abs(v) * 0.6)); parsedAnySetting = true }
                } else if currentSection.contains("technicolor") || currentSection.contains("dpx") {
                    if let v = nums.first { cfg.saturation = max(cfg.saturation, min(1.6, 1.0 + v * 0.35)); parsedAnySetting = true }
                } else if currentSection.contains("clarity") {
                    if let v = nums.first { cfg.sharpen = max(cfg.sharpen, min(1.2, abs(v) * 0.6)); parsedAnySetting = true }
                }
            case "tonemaptype", "filmic":
                if let v = nums.first, v > 0 { cfg.filmic = max(cfg.filmic, 0.45); parsedAnySetting = true }
            case "temperature", "whitepoint_temp":
                if let v = nums.first {
                    let norm = v > 100 ? (v - 6500.0) / 3500.0 : v
                    cfg.warmth = max(-0.8, min(0.8, norm * 0.4))
                    parsedAnySetting = true
                }
            case "rgbgain", "gain", "rgb_lift", "lift":
                if nums.count >= 3 {
                    let warmShift = (nums[0] - nums[2]) * 0.45
                    cfg.warmth = max(-0.8, min(0.8, cfg.warmth + warmShift))
                    parsedAnySetting = true
                }
            default:
                break
            }
        }

        if hasTechniqueList {
            if activeTechniques.contains(where: { $0.contains("sharpen") || $0.contains("cas") || $0.contains("clarity") }) && cfg.sharpen == 0 {
                cfg.sharpen = 0.45; parsedAnySetting = true
            }
            if activeTechniques.contains(where: { $0.contains("bloom") || $0.contains("hdr") }) && cfg.bloom == 0 {
                cfg.bloom = 0.25; parsedAnySetting = true
            }
            if activeTechniques.contains(where: { $0.contains("aces") || $0.contains("tonemap") }) && cfg.filmic == 0 {
                cfg.filmic = 0.40; parsedAnySetting = true
            }
            if activeTechniques.contains(where: { $0.contains("curves") }) && cfg.curves == 0 {
                cfg.curves = 0.30; parsedAnySetting = true
            }
            if activeTechniques.contains(where: { $0.contains("vignette") }) && cfg.vignette == 0 {
                cfg.vignette = 0.20; parsedAnySetting = true
            }
        }
        return parsedAnySetting ? cfg : nil
    }
}

enum ReShadeSettings {
    private static let storageKey = "subinReShadeConfigV1"

    static var current: ReShadeConfig {
        get {
            guard let data = UserDefaults.standard.data(forKey: storageKey),
                  let decoded = try? JSONDecoder().decode(ReShadeConfig.self, from: data) else {
                return ReShadeConfig()
            }
            return decoded
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: storageKey)
            }
            applyToRenderer(newValue)
        }
    }

    static func applyToRenderer(_ config: ReShadeConfig = current) {
        var uniforms = config.toUniforms()
        withUnsafePointer(to: &uniforms) { ptr in
            PGSetReShade(ptr)
        }
    }

    static func installedINIPresets(in modsDir: URL) -> [(name: String, url: URL)] {
        ModFiles.scan(modsDir)
            .filter { $0.isEnabled && $0.url.pathExtension.lowercased() == "ini" }
            .map { (name: $0.url.deletingPathExtension().lastPathComponent, url: $0.url) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
