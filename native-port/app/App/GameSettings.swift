import Foundation

/// Output image enlargement from internal render resolution to screen pixels.
enum UpscalerMode: Int, CaseIterable {
    case off = 0
    case sharpen = 1
    case metalFX = 2

    var title: String {
        switch self {
        case .off: return L10n.text("Tắt")
        case .sharpen: return L10n.text("Sharpen (+FPS)")
        case .metalFX: return L10n.text("MetalFX (iOS 16+)")
        }
    }

    var detail: String {
        switch self {
        case .off: return L10n.text("Xuất thẳng khung hình gốc; nhẹ nhất.")
        case .sharpen: return L10n.text("Làm nét 1-pass siêu nhẹ (~0 MB RAM), nét hơn hẳn khi chạy 540p/720p.")
        case .metalFX: return L10n.text("MetalFX Spatial của Apple: khử răng cưa mượt hơn, tốn thêm ~50-100 MB RAM.")
        }
    }
}

/// How the engine starts: the same two choices as the web build's loading
/// screen (Story Mode / Sandbox Mode). Raw values are the engine's start mode.
enum GameMode: Int, CaseIterable {
    case story = 1
    case sandbox = 2

    var title: String { self == .story ? L10n.text("Cốt truyện") : L10n.text("Tự do") }
    var detail: String {
        switch self {
        case .story: return L10n.text("Tiếp tục bản lưu gần nhất hoặc bắt đầu cốt truyện mới.")
        case .sandbox: return L10n.text("Khám phá bản đồ và thử mọi vũ khí trong chế độ tự do.")
        }
    }
}

/// Player preferences, kept in UserDefaults across launches.
final class GameSettings {
    static let shared = GameSettings()
    private let defaults = UserDefaults.standard

    var gyroAim: GyroAimMode {
        get { GyroAimMode(rawValue: defaults.integer(forKey: "gyroAim")) ?? .off }
        set { defaults.set(newValue.rawValue, forKey: "gyroAim") }
    }
    var gyroSensitivity: Double {
        get { defaults.object(forKey: "gyroSensitivity") as? Double ?? 1.0 }
        set { defaults.set(newValue, forKey: "gyroSensitivity") }
    }
    var gyroInvertY: Bool {
        get { defaults.bool(forKey: "gyroInvertY") }
        set { defaults.set(newValue, forKey: "gyroInvertY") }
    }
    var invertLookY: Bool {
        get { defaults.bool(forKey: "invertLookY") }
        set { defaults.set(newValue, forKey: "invertLookY") }
    }

    var tiltSteer: TiltSteerMode {
        get { TiltSteerMode(rawValue: defaults.integer(forKey: "tiltSteer")) ?? .off }
        set { defaults.set(newValue.rawValue, forKey: "tiltSteer") }
    }
    /// Phone rotation, in degrees, for full steering lock.
    var tiltFullLock: Double {
        get { defaults.object(forKey: "tiltFullLock") as? Double ?? 22 }
        set { defaults.set(min(max(newValue, 10), 45), forKey: "tiltFullLock") }
    }

    /// Your own server with the game files, e.g. https://my-pc.tailnet.ts.net.
    /// A cloud build can bake in a default (Info.plist PGDefaultAssetServer).
    var assetServer: String {
        get {
            if let saved = defaults.string(forKey: "assetServer"), !saved.isEmpty { return saved }
            return Bundle.main.object(forInfoDictionaryKey: "PGDefaultAssetServer") as? String ?? ""
        }
        set { defaults.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "assetServer") }
    }

    // Touch controls.
    var controlOpacity: Double {
        get { defaults.object(forKey: "controlOpacity") as? Double ?? 0.8 }
        set { defaults.set(min(max(newValue, 0.2), 1), forKey: "controlOpacity") }
    }
    var controlScale: Double {
        get { defaults.object(forKey: "controlScale") as? Double ?? 1.0 }
        set { defaults.set(min(max(newValue, 0.7), 1.5), forKey: "controlScale") }
    }
    var lookSensitivity: Double {
        get { defaults.object(forKey: "lookSensitivity") as? Double ?? 2.5 }
        set { defaults.set(min(max(newValue, 0.5), 10.0), forKey: "lookSensitivity") }
    }
    /// Camera speed while aiming (the game slows the camera when aiming).
    var aimSensitivity: Double {
        get { defaults.object(forKey: "aimSensitivity") as? Double ?? 2.5 }
        set { defaults.set(min(max(newValue, 0.5), 10.0), forKey: "aimSensitivity") }
    }
    /// Fire also locks on, like the classic mobile GTA ports.
    var fireAlsoAims: Bool {
        get { defaults.object(forKey: "fireAlsoAims") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "fireAlsoAims") }
    }

    /// GTA's targeting preference: 0 traditional lock, 1 assisted aim,
    /// 2 assisted free aim, 3 free aim. Touch play defaults to assisted.
    var targetingMode: Int {
        get { defaults.object(forKey: "targetingMode") as? Int ?? 1 }
        set { defaults.set(newValue, forKey: "targetingMode") }
    }
    static let targetingTitles = [L10n.text("Traditional lock-on"), L10n.text("Assisted aim"), L10n.text("Assisted free aim"), L10n.text("Free aim")]

    /// nil until the player has chosen on the launch screen.
    /// Only the Los Santos map is exposed in SUBIN V.
    var sandboxMap: Int {
        get { 0 }
        set { defaults.set(0, forKey: "sandboxMap") }
    }
    static let sandboxMapTitles = ["Los Santos"]
    var gameModeChoice: GameMode? {
        get { (defaults.object(forKey: "gameMode") as? Int).flatMap(GameMode.init) }
        set { defaults.set(newValue?.rawValue, forKey: "gameMode") }
    }
    /// Sandbox was the only mode before the choice existed.
    var gameMode: GameMode {
        get { gameModeChoice ?? .sandbox }
        set { gameModeChoice = newValue }
    }

    // Graphics. The default comes from the measured device tier.
    lazy var tier = DeviceTier.probe()
    var graphicsPreset: GraphicsPreset {
        get {
            if defaults.object(forKey: "graphicsPreset") != nil,
               let preset = GraphicsPreset(rawValue: defaults.integer(forKey: "graphicsPreset")),
               tier.allowed.contains(preset) {
                return preset
            }
            return tier.recommended
        }
        set { defaults.set(tier.allowed.contains(newValue) ? newValue.rawValue : tier.recommended.rawValue, forKey: "graphicsPreset") }
    }
    var resolutionScale: Double {
        get {
            if let saved = defaults.object(forKey: "resolutionScale") as? Double { return min(max(saved, 0.5), 1.0) }
            switch tier.performanceClass {
            case .legacy: return 0.85
            case .low: return 0.9
            case .mid, .high: return 1.0
            }
        }
        set { defaults.set(min(max(newValue, 0.5), 1.0), forKey: "resolutionScale") }
    }
    /// Render at the screen's shape instead of a stretched 16:9 picture.
    /// Render height in pixels, changeable while playing; 0 follows the detail preset.
    var renderHeight: Int {
        get { defaults.integer(forKey: "renderHeight") }
        set { defaults.set(max(0, newValue), forKey: "renderHeight") }
    }
    var matchScreenShape: Bool {
        get { defaults.object(forKey: "matchScreenShape") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "matchScreenShape") }
    }
    /// A hardware keyboard and mouse play through the game's own PC controls (on by default).
    var keyboardMouse: Bool {
        get { defaults.object(forKey: "keyboardMouse") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "keyboardMouse") }
    }
    /// Left/right buttons instead of the steering stick in vehicles. Off by default.
    var steeringButtons: Bool {
        get { defaults.bool(forKey: "steeringButtons") }
        set { defaults.set(newValue, forKey: "steeringButtons") }
    }
    var hideTouchWithController: Bool {
        get { defaults.object(forKey: "hideTouchWithController") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "hideTouchWithController") }
    }
    var engineMemoryMB: Int {
        get { defaults.integer(forKey: "engineMemoryMB") }
        set { defaults.set(newValue <= 0 ? 0 : min(max(newValue, 3072), 16384), forKey: "engineMemoryMB") }
    }
    var sixtyFPS: Bool { frameRateCap != 30 }
    /// Frame rate cap: 30, 60, or 0 for unlocked (up to the screen's refresh rate, 120 on ProMotion).
    var frameRateCap: Int {
        get {
            if let cap = defaults.object(forKey: "frameRateCap") as? Int,
               tier.allowedFrameRates.contains(cap) { return cap }
            if let old = defaults.object(forKey: "sixtyFPS") as? Bool { return old ? 60 : 30 }
            return tier.recommendedFrameRate
        }
        set { defaults.set(tier.allowedFrameRates.contains(newValue) ? newValue : tier.recommendedFrameRate, forKey: "frameRateCap") }
    }
    static func frameRateTitle(_ cap: Int) -> String { cap == 0 ? L10n.text("Unlocked") : "\(cap) FPS" }
    /// Lower ProMotion pace to 40 FPS (120/3) automatically when device gets hot or drops below 47 FPS.
    var autoFPSWhenHot: Bool {
        get { defaults.object(forKey: "autoFPSWhenHot") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "autoFPSWhenHot") }
    }
    var showFPS: Bool {
        get { defaults.object(forKey: "showFPS") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "showFPS") }
    }
    var minimapTop: Bool {
        get { defaults.object(forKey: "minimapTop") as? Bool ?? false }
        set { defaults.set(newValue, forKey: "minimapTop") }
    }
    /// Output upscaler mode (Sharpen on by default for crisp 720p/540p without extra VRAM).
    var upscaler: UpscalerMode {
        get {
            if let raw = defaults.object(forKey: "upscalerMode") as? Int,
               let mode = UpscalerMode(rawValue: raw) {
                return mode == .metalFX && tier.performanceClass == .legacy ? .sharpen : mode
            }
            return .sharpen
        }
        set {
            defaults.set(
                newValue == .metalFX && tier.performanceClass == .legacy
                    ? UpscalerMode.sharpen.rawValue
                    : newValue.rawValue,
                forKey: "upscalerMode"
            )
        }
    }

    /// Grass rendering density (0..3, or -1 auto from preset). Level 0 strips extra 3D grass for weak/4 GB devices.
    var grassQuality: GrassQualityLevel {
        get {
            guard defaults.object(forKey: "grassQualityLevel") != nil,
                  let level = GrassQualityLevel(rawValue: defaults.integer(forKey: "grassQualityLevel")) else {
                return .minimal
            }
            return level
        }
        set { defaults.set(newValue.rawValue, forKey: "grassQualityLevel") }
    }

    /// Ambient NPC & traffic population density (0 / 10 / 25%, or -1 auto from preset).
    var populationDensity: PopulationDensityLevel {
        get {
            guard defaults.object(forKey: "populationDensityLevel") != nil,
                  let level = PopulationDensityLevel(rawValue: defaults.integer(forKey: "populationDensityLevel")) else {
                return .p10
            }
            return level
        }
        set { defaults.set(newValue.rawValue, forKey: "populationDensityLevel") }
    }

    /// Advanced GTA graphics controls, clamped by the active device tier at launch.
    var anisotropicFiltering: Int {
        get { min(max(defaults.object(forKey: "anisotropicFiltering") as? Int ?? 0, 0), 4) }
        set { defaults.set(min(max(newValue, 0), 4), forKey: "anisotropicFiltering") }
    }
    var waterQuality: Int {
        get { min(max(defaults.object(forKey: "waterQuality") as? Int ?? 0, 0), 2) }
        set { defaults.set(min(max(newValue, 0), 2), forKey: "waterQuality") }
    }
    var particleQuality: Int {
        get { min(max(defaults.object(forKey: "particleQuality") as? Int ?? 0, 0), 2) }
        set { defaults.set(min(max(newValue, 0), 2), forKey: "particleQuality") }
    }
    /// World detail distance, deliberately capped to avoid road/LOD starvation on 3–4 GB devices.
    var detailDistance: Double {
        get { min(max(defaults.object(forKey: "detailDistance") as? Double ?? 0.5, 0.25), 1.0) }
        set { defaults.set(min(max(newValue, 0.25), 1.0), forKey: "detailDistance") }
    }

    /// Shadow map resolution & edge sharpness (-1 off, 0 soft/low, 1 crisp high, 2 sharpest, or -2 auto).
    var shadowSharpness: ShadowSharpnessLevel {
        get {
            guard defaults.object(forKey: "shadowSharpnessLevel") != nil,
                  let level = ShadowSharpnessLevel(rawValue: defaults.integer(forKey: "shadowSharpnessLevel")) else {
                return .soft
            }
            return level
        }
        set { defaults.set(newValue.rawValue, forKey: "shadowSharpnessLevel") }
    }

    // Crash fallback: a launch that never reached a stable world is treated
    // as a memory kill, and the last preset that worked is restored.
    private var bootPending: Bool {
        get { defaults.bool(forKey: "graphicsBootPending") }
        set { defaults.set(newValue, forKey: "graphicsBootPending") }
    }
    private var lastGoodPreset: GraphicsPreset? {
        get { (defaults.object(forKey: "lastGoodPreset") as? Int).flatMap(GraphicsPreset.init) }
        set { defaults.set(newValue?.rawValue, forKey: "lastGoodPreset") }
    }
    /// What changed after a launch that did not finish (shown once, in a popup, on the next start).
    struct BootRecovery {
        let failed: GraphicsPreset
        let fallback: GraphicsPreset
        /// The custom resolution that was set back to Auto, if any.
        let resetHeight: Int?
        let processAllowanceMB: Int
    }
    /// Lowers the settings when the previous launch failed. Returns what changed, or nil.
    func recoverFromFailedBoot() -> BootRecovery? {
        #if targetEnvironment(simulator)
        // Simulator runs are often stopped from Xcode; only phones need this (unless testing it).
        if !ProcessInfo.processInfo.arguments.contains("--simulate-failed-boot") { bootPending = false; return nil }
        #endif
        guard bootPending else { return nil }
        bootPending = false
        // Devices with 6GB+ RAM (iOS reports ~5500+ MB on 6 GB iPhones) have plenty of memory.
        // Never automatically downgrade graphics or reset custom resolution on these devices.
        if tier.physicalMemoryMB >= 5400 { return nil }
        let failed = graphicsPreset
        // A preset that already ran stably on this phone is not the problem (the app was more likely
        // closed by an update or by Xcode): keep it, and only undo a resolution raised above it.
        let fallback = lastGoodPreset == failed ? failed
            : lastGoodPreset.flatMap { $0.rawValue < failed.rawValue ? $0 : nil }
            ?? GraphicsPreset(rawValue: max(0, min(failed.rawValue - 1, tier.recommended.rawValue))) ?? .performance
        // A custom resolution above the fallback's own also costs memory: back to Auto (unless that
        // resolution already ran stably with this preset).
        let provenHeight = fallback == lastGoodPreset ? defaults.integer(forKey: "lastGoodRenderHeight") : 0
        let resetHeight = renderHeight > max(fallback.height, provenHeight) ? renderHeight : nil
        guard fallback != failed || resetHeight != nil else { return nil }
        graphicsPreset = fallback
        if resetHeight != nil { renderHeight = 0 }
        return BootRecovery(failed: failed, fallback: fallback, resetHeight: resetHeight, processAllowanceMB: tier.processAllowanceMB)
    }
    /// "Try again anyway" in the popup: put the settings back as they were.
    func undoRecovery(_ recovery: BootRecovery) {
        graphicsPreset = recovery.failed
        if let height = recovery.resetHeight { renderHeight = height }
    }
    func markBootStarted() { bootPending = true }
    /// Leaving the app is not a crash.
    func markBootInterrupted() { bootPending = false }
    func markBootStable() {
        bootPending = false
        lastGoodPreset = graphicsPreset
        defaults.set(renderHeight == 0 ? graphicsPreset.height : renderHeight, forKey: "lastGoodRenderHeight")
    }
}
