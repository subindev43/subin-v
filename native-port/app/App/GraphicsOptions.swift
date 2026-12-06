import Foundation
import Metal
import UIKit
import os

enum GrassQualityLevel: Int, CaseIterable {
    case auto = -1
    case minimal = 0
    case normal = 1
    case high = 2
    case ultra = 3

    var title: String {
        switch self {
        case .auto: return L10n.text("Tự động (theo cấu hình)")
        case .minimal: return L10n.text("Tắt cỏ 3D / Tối ưu máy yếu (0)")
        case .normal: return L10n.text("Thấp / Vừa (1)")
        case .high: return L10n.text("Cao (2)")
        case .ultra: return L10n.text("Rất cao (3)")
        }
    }
}

enum PopulationDensityLevel: Int, CaseIterable {
    case auto = -1
    case p0 = 0
    case p10 = 10
    case p25 = 25

    var title: String {
        switch self {
        case .auto: return L10n.text("Tự động (theo cấu hình)")
        case .p0: return L10n.text("0% (Trống đường · Max FPS/RAM)")
        case .p10: return L10n.text("10% (Rất thưa · Máy yếu)")
        case .p25: return L10n.text("25% (Nhẹ · Bản Lite)")
        }
    }

    var cliValue: String {
        switch self {
        case .auto: return ""
        case .p0: return "0"
        case .p10: return "0.1"
        case .p25: return "0.25"
        }
    }

    var xmlValue: String {
        switch self {
        case .auto: return ""
        case .p0: return "0.000000"
        case .p10: return "0.100000"
        case .p25: return "0.250000"
        }
    }
}

enum ShadowSharpnessLevel: Int, CaseIterable {
    case auto = -2
    case off = -1
    case soft = 0
    case sharp = 1
    case ultraSharp = 2

    var title: String {
        switch self {
        case .auto: return L10n.text("Tự động (theo cấu hình)")
        case .off: return L10n.text("Tắt bóng (Max FPS / Máy yếu)")
        case .soft: return L10n.text("Mờ / Cơ bản (Nhẹ)")
        case .sharp: return L10n.text("Rõ nét (High · Cân bằng)")
        case .ultraSharp: return L10n.text("Sắc nét tối đa (Crisp)")
        }
    }
}

struct ResolvedGraphicsProfile {
    let isLegacyTier: Bool
    let canHighTex: Bool
    let textureQuality: Int
    let anisotropicFiltering: Int
    let shadowQuality: Int
    let softShadows: Int
    let shadowDistance: String
    let reflectionQuality: Int
    let reflectionMipBlur: Bool
    let particleQuality: Int
    let grassQuality: Int
    let fxaa: Bool
    let densityCLI: String
    let densityXML: String
    let lodCLI: String
    let lodXML: String
    let signatureTag: String
}

/// Graphics presets. The engine reads quality settings once at boot; only the
/// resolution can change while it runs.
enum GraphicsPreset: Int, CaseIterable {
    case battery, performance, balanced, quality, ultra, max

    /// A physical-device policy, not an artistic quality setting. Older phones
    /// must not expose the same resolution/FPS envelope as ProMotion devices.
    static func clamped(_ preset: GraphicsPreset, for tier: DeviceTier) -> GraphicsPreset {
        switch tier.performanceClass {
        case .legacy: return .battery
        case .low: return GraphicsPreset(rawValue: Swift.min(preset.rawValue, GraphicsPreset.performance.rawValue)) ?? .performance
        case .mid: return GraphicsPreset(rawValue: Swift.min(preset.rawValue, GraphicsPreset.balanced.rawValue)) ?? .balanced
        case .high: return preset
        }
    }

    var title: String { [L10n.text("Tiết kiệm pin"), L10n.text("Ưu tiên mượt"), L10n.text("Cân bằng"), L10n.text("Rõ nét"), L10n.text("Cao"), L10n.text("Tối đa (4K)")][rawValue] }
    /// Render height in pixels; width follows the screen's shape.
    var height: Int { [432, 540, 720, 900, 1080, 2160][rawValue] }
    var detail: String {
        [L10n.text("432p · ít tốn RAM và pin"), L10n.text("540p · giảm hiệu ứng nặng"), L10n.text("720p · cân bằng hình ảnh và tốc độ"),
         L10n.text("900p · tăng chi tiết và khoảng nhìn"), L10n.text("1080p · bóng và phản chiếu cao"),
         L10n.text("2160p (4K) · chi tiết đồ họa tối đa (Native 4K)")][rawValue]
    }

    /// Resolves unified engine CLI flags and settings.xml values including player overrides.
    func resolvedProfile(for tier: DeviceTier, settings: GameSettings = .shared) -> ResolvedGraphicsProfile {
        let isLegacyTier = tier.performanceClass == .legacy || (tier.processAllowanceMB > 0 && tier.processAllowanceMB <= 2150)
        let tightFreeTier = !isLegacyTier && (tier.processAllowanceMB > 0 && tier.processAllowanceMB <= 2750)
        let canHighTex = tier.performanceClass == .high && tier.supportsBCTextures
        let tex = tier.performanceClass == .legacy ? 0 : tier.performanceClass == .low ? 1 : 2
        let af = Swift.min(settings.anisotropicFiltering, tier.performanceClass == .legacy ? 1 : tier.performanceClass == .low ? 2 : 4)
        let refl = isLegacyTier ? 0 : Swift.min(Swift.max(settings.waterQuality, 0), tier.performanceClass == .high ? 2 : 1)
        let particle = Swift.min(Swift.max(settings.particleQuality, 0), tier.performanceClass == .legacy ? 0 : tier.performanceClass == .low ? 1 : 2)
        let fxaa = true

        let baseGrass = (!isLegacyTier && self == .max && tier.processAllowanceMB >= 4800) ? 1 : 0
        let grass = settings.grassQuality == .auto ? baseGrass : settings.grassQuality.rawValue

        let baseShadow: Int
        if isLegacyTier { baseShadow = -1 }
        else if tier.processAllowanceMB > 3400 && self == .max { baseShadow = 1 }
        else if !tightFreeTier && rawValue >= GraphicsPreset.balanced.rawValue { baseShadow = 0 }
        else if tightFreeTier && rawValue >= GraphicsPreset.quality.rawValue { baseShadow = 0 }
        else { baseShadow = -1 }

        let shadow: Int
        let softShadows: Int
        let shadowDistance: String
        switch settings.shadowSharpness {
        case .auto:
            shadow = baseShadow
            softShadows = 0
            shadowDistance = "1.000000"
        case .off:
            shadow = -1
            softShadows = 0
            shadowDistance = "1.000000"
        case .soft:
            shadow = 0
            softShadows = 0
            shadowDistance = "1.000000"
        case .sharp:
            shadow = 1
            softShadows = 1
            shadowDistance = "1.250000"
        case .ultraSharp:
            shadow = 2
            softShadows = 0
            shadowDistance = "1.500000"
        }

        let baseDensityCLI: String
        let baseDensityXML: String
        var lodCLI: String
        var lodXML: String
        if isLegacyTier {
            baseDensityCLI = "0"; baseDensityXML = "0.000000"
            lodCLI = "0"; lodXML = "0.000000"
        } else {
            switch self {
            case .battery, .performance:
                baseDensityCLI = "0"; baseDensityXML = "0.000000"
                lodCLI = "0"; lodXML = "0.000000"
            case .balanced:
                baseDensityCLI = tightFreeTier ? "0" : "0.1"
                baseDensityXML = tightFreeTier ? "0.000000" : "0.100000"
                lodCLI = "0.1"; lodXML = "0.100000"
            case .quality, .ultra:
                baseDensityCLI = tightFreeTier ? "0.1" : "0.25"
                baseDensityXML = tightFreeTier ? "0.100000" : "0.250000"
                lodCLI = "0.35"; lodXML = "0.400000"
            case .max:
                baseDensityCLI = "0.5"; baseDensityXML = "0.500000"
                lodCLI = "0.6"; lodXML = "0.600000"
            }
        }

        let detail = settings.detailDistance
        let distanceScale = Swift.min(Swift.max(detail, 0.25), tierCap(for: tier))
        lodCLI = String(format: "%.2f", Double(lodCLI)! * distanceScale)
        lodXML = String(format: "%.6f", Double(lodXML)! * distanceScale)
        let densityCLI = settings.populationDensity == .auto ? baseDensityCLI : settings.populationDensity.cliValue
        let densityXML = settings.populationDensity == .auto ? baseDensityXML : settings.populationDensity.xmlValue
        let sig = "g\(grass)-d\(densityCLI)-s\(shadow)-\(softShadows)-lod\(lodCLI)"

        return ResolvedGraphicsProfile(
            isLegacyTier: isLegacyTier,
            canHighTex: canHighTex,
            textureQuality: tex,
            anisotropicFiltering: af,
            shadowQuality: shadow,
            softShadows: softShadows,
            shadowDistance: shadowDistance,
            reflectionQuality: refl,
            reflectionMipBlur: refl > 0,
            particleQuality: particle,
            grassQuality: grass,
            fxaa: fxaa,
            densityCLI: densityCLI,
            densityXML: densityXML,
            lodCLI: lodCLI,
            lodXML: lodXML,
            signatureTag: sig
        )
    }

    private func tierCap(for tier: DeviceTier) -> Double {
        switch tier.performanceClass {
        case .legacy: return 0.55
        case .low: return 0.70
        case .mid: return 0.85
        case .high: return 1.0
        }
    }

    /// Engine command-line options. Always override GPU Level-0 auto-detection
    /// (`Default Selected Level 0 for GPU` forces TextureQuality=2 / GrassQuality=1 / ShadowQuality=1)
    /// while keeping shaderQuality pinned to 1 for Metal.
    func engineOptions(for tier: DeviceTier, settings: GameSettings = .shared) -> [String] {
        let p = resolvedProfile(for: tier, settings: settings)
        return [
            "-shaderQuality=1",
            "-textureQuality=\(p.textureQuality)",
            "-shadowQuality=\(p.shadowQuality)",
            "-reflectionQuality=\(p.reflectionQuality)",
            "-anisotropicFiltering=\(p.anisotropicFiltering)",
            "-waterQuality=\(p.reflectionQuality)",
            "-particleQuality=\(p.particleQuality)",
            "-grassQuality=\(p.grassQuality)",
            "-cityDensity=\(p.densityCLI)",
            "-lodScale=\(p.lodCLI)",
            "-pedLodBias=0",
            "-vehicleLodBias=0",
            "-pedVariety=\(p.densityCLI)",
            "-vehicleVariety=\(p.densityCLI)"
        ]
    }

    var engineOptions: [String] {
        engineOptions(for: DeviceTier.probe(), settings: .shared)
    }
}

/// What this device can afford, measured before the engine starts.
struct DeviceTier {
    /// Measured OS process allowance for diagnostics; never an allocation cap.
    let processAllowanceMB: Int
    let physicalMemoryMB: Int
    let model: String
    let supportsBCTextures: Bool

    enum PerformanceClass { case legacy, low, mid, high }
    var performanceClass: PerformanceClass {
        // A11 / 3 GB-class devices (iPhone 8/X, XR, SE 2) need a 432p / 30 FPS / low-memory envelope.
        if physicalMemoryMB <= 3150 || model.hasPrefix("iPhone10") { return .legacy }
        if physicalMemoryMB <= 4000 { return .low }
        if physicalMemoryMB <= 6000 { return .mid }
        return .high
    }

    var maximumRenderHeight: Int {
        switch performanceClass {
        case .legacy: return 432
        case .low: return 540
        case .mid: return 720
        case .high: return 900
        }
    }

    /// Keep 60 FPS off the menu on devices where sustained headroom is not realistic.
    var allowedFrameRates: [Int] {
        switch performanceClass {
        case .legacy: return [30]
        case .low: return [30, 60]
        case .mid, .high: return [30, 60]
        }
    }

    static func probe() -> DeviceTier {
        var info = utsname(); uname(&info)
        let model = withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let device = MTLCreateSystemDefaultDevice()
        let supportsBC: Bool
        let memMB = Int(ProcessInfo.processInfo.physicalMemory / 1_048_576)
        if #available(iOS 16.4, *) { supportsBC = device?.supportsBCTextureCompression ?? false }
        else { supportsBC = false }
        return DeviceTier(processAllowanceMB: Self.measureProcessAllowanceMB(),
                          physicalMemoryMB: memMB,
                          model: model,
                          supportsBCTextures: supportsBC)
    }

    /// Jetsam limit = memory still available + what the app already uses.
    private static func measureProcessAllowanceMB() -> Int {
        var vm = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        let footprint = result == KERN_SUCCESS ? Int(vm.phys_footprint) : 0
        return (Int(os_proc_available_memory()) + footprint) / 1_048_576
    }

    /// Default FPS target tuned by device model, not just RAM. Max-sized Pro Max models and newer A15+ devices have enough thermal/GPU headroom for 60 FPS; compact/older models default to stable 30 FPS.
    var recommendedFrameRate: Int {
        if model.hasPrefix("iPhone10") || model.hasPrefix("iPhone11,2") || model.hasPrefix("iPhone12,1") || model.hasPrefix("iPhone13,1") || model.hasPrefix("iPhone14,4") { return 30 }
        if model.hasPrefix("iPhone11,4") || model.hasPrefix("iPhone11,6") || model.hasPrefix("iPhone13,") || model.hasPrefix("iPhone14,") || model.hasPrefix("iPhone15,") || model.hasPrefix("iPhone16,") { return 60 }
        return performanceClass == .legacy || performanceClass == .low ? 30 : 60
    }

    /// Recommend from the device's actual RAM and GPU envelope.
    var recommended: GraphicsPreset {
        switch performanceClass {
        case .legacy: return .battery
        case .low: return .performance
        case .mid: return .balanced
        case .high: return .quality
        }
    }
    /// Presets exposed to the user, bounded by the device's safe render envelope.
    var allowed: [GraphicsPreset] {
        switch performanceClass {
        case .legacy: return [.battery, .performance]
        case .low: return [.performance, .balanced]
        case .mid: return [.performance, .balanced, .quality]
        case .high: return [.balanced, .quality, .ultra]
        }
    }
    /// Presets shown with a warning because they may run out of memory or heat up.
    func risky(_ preset: GraphicsPreset) -> Bool { preset.rawValue > recommended.rawValue }
    var summary: String { "\(model) · \(String(format: "%.1f", Double(physicalMemoryMB) / 1024)) GB RAM\(supportsBCTextures ? " · BC textures" : "")" }
}

enum GraphicsConfiguration {
    /// The screen's height in pixels (the "Native" resolution).
    static var nativeHeight: Int {
        let screen = UIScreen.main
        let raw = Int(Swift.min(screen.nativeBounds.width, screen.nativeBounds.height))
        return raw > 0 ? raw : 720
    }
    /// Resolutions offered in Settings, besides "Auto" (the detail preset's own).
    static var resolutionChoices: [Int] {
        switch GameSettings.shared.tier.performanceClass {
        case .legacy: return [432]
        case .low: return [432, 540]
        case .mid: return [540, 720]
        case .high: return [720, 900]
        }
    }
    /// Width/height to render at: the chosen height (or the preset's), shaped like the screen so the
    /// picture is not stretched.
    static func size(for preset: GraphicsPreset, renderHeight: Int, screen: CGSize, matchScreenShape: Bool) -> (Int, Int) {
        let aspect = matchScreenShape && screen.height > 0 ? Swift.max(screen.width, screen.height) / Swift.min(screen.width, screen.height) : 16.0 / 9.0
        var height = Double(renderHeight > 0 ? renderHeight : preset.height)
        height = Swift.min(Swift.max(height, 360), 2160.0)
        let width = Swift.min(height * aspect, 3840.0)
        func even(_ value: Double) -> Int { Int(value.rounded()) & ~1 }
        return (Swift.max(even(width), 320), Swift.max(even(height), 240))
    }

    /// Updates output upscaler mode and target drawable pixel size cleanly without touching game backbuffer.
    static func applyUpscaler(_ settings: GameSettings, screen: CGSize) {
        let native = UIScreen.main.nativeBounds
        let screenPxW = Int(Swift.max(native.width, native.height))
        let screenPxH = Int(Swift.min(native.width, native.height))
        let fallbackW = Swift.max(320, Int(Swift.max(screen.width, screen.height) * UIScreen.main.scale))
        let fallbackH = Swift.max(240, Int(Swift.min(screen.width, screen.height) * UIScreen.main.scale))
        let rawW = screenPxW > 0 ? screenPxW : fallbackW
        let rawH = screenPxH > 0 ? screenPxH : fallbackH
        let outCap: Int
        switch settings.tier.performanceClass {
        case .legacy: outCap = 720
        case .low: outCap = 900
        case .mid: outCap = 1200
        case .high: outCap = 1600
        }
        let outH = Swift.min(rawH, outCap) & ~1
        let outW: Int
        if settings.matchScreenShape {
            let aspect = rawH > 0 ? Double(rawW) / Double(rawH) : 16.0 / 9.0
            outW = (Int((Double(outH) * aspect).rounded()) & ~1)
        } else {
            outW = (Int((Double(outH) * 16.0 / 9.0).rounded()) & ~1)
        }
        PGSetUpscaler(Int32(settings.upscaler.rawValue), Int32(outW), Int32(outH))
    }

    /// Pass the chosen settings to the engine. Call before PGStartEngine.
    static func apply(_ settings: GameSettings, screen: CGSize) -> String {
        PGSetEngineMemoryMB(Int32(settings.engineMemoryMB))
        let preset = settings.graphicsPreset
        let requestedHeight = settings.renderHeight > 0 ? settings.renderHeight : preset.height
        let scaledHeight = Int((Double(requestedHeight) * settings.resolutionScale).rounded())
        let safeHeight = Swift.min(scaledHeight, settings.tier.maximumRenderHeight)
        let (width, height) = size(for: preset, renderHeight: safeHeight, screen: screen, matchScreenShape: settings.matchScreenShape)
        let options = preset.engineOptions(for: settings.tier, settings: settings)
        var pointers = options.map { strdup($0) }
        defer { pointers.forEach { free($0) } }
        pointers.withUnsafeMutableBufferPointer { buffer in
            buffer.baseAddress!.withMemoryRebound(to: UnsafePointer<CChar>?.self, capacity: buffer.count) {
                PGConfigureEngine($0, UInt32(buffer.count), Int32(width), Int32(height), settings.frameRateCap == 60 ? 1 : settings.frameRateCap == 30 ? 2 : 0)
            }
        }
        // Even frame pacing: VSync is kept off in settings.xml so ProMotion divisors (30, 40, 60 FPS) pace cleanly without double-vsync judder.
        let cap = settings.frameRateCap
        PGSetPresentPacing(cap > 0 && cap < UIScreen.main.maximumFramesPerSecond ? 1.0 / Double(cap) : 0)
        applyUpscaler(settings, screen: screen)
        return "\(preset.title) \(width)×\(height) at \(GameSettings.frameRateTitle(settings.frameRateCap)) · \(settings.upscaler.title)"
    }
}
