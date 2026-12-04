import SwiftUI
import UIKit

struct CheatItem: Identifiable {
    let id = UUID()
    let code: String
    let name: String
    let desc: String
    let category: String
}

let CHEAT_LIST: [CheatItem] = [
    CheatItem(code: "PAINKILLER", name: "Bất tử 5 phút", desc: "Không nhận sát thương trong 5 phút", category: "Lite"),
    CheatItem(code: "TOOLUP", name: "Súng & Đạn đầy đủ", desc: "Nhận full tất cả vũ khí và đạn", category: "Lite"),
    CheatItem(code: "TURTLE", name: "Máu & Giáp đầy", desc: "Hồi phục 100% máu, giáp và sửa xe", category: "Lite"),
    CheatItem(code: "MAKEITRAIN", name: "Đổi Thời Tiết", desc: "Chuyển đổi nắng, mưa, bão sấm chớp", category: "Lite")
]

struct SpawnerPreset: Identifiable {
    let id = UUID()
    let name: String
    let model: String
    let icon: String
    let category: String
}

let COMMON_VEHICLES: [SpawnerPreset] = [
    SpawnerPreset(name: "Mercedes-Benz SLK 55 AMG (Mod RPF)", model: "mbslk", icon: "car.side.fill", category: "Xe Mod (RPF)"),
    SpawnerPreset(name: "Karin Sultan", model: "sultan", icon: "car.fill", category: "Xe 4 cửa"),
    SpawnerPreset(name: "Truffade Adder (Bugatti)", model: "adder", icon: "car.side.fill", category: "Siêu xe"),
    SpawnerPreset(name: "Pegassi Zentorno", model: "zentorno", icon: "car.side.fill", category: "Siêu xe"),
    SpawnerPreset(name: "Progen T20 (McLaren)", model: "t20", icon: "car.side.fill", category: "Siêu xe"),
    SpawnerPreset(name: "Armored Kuruma (Chống đạn)", model: "kuruma", icon: "shield.righthalf.filled", category: "Bọc thép"),
    SpawnerPreset(name: "Duke O'Death", model: "duke2", icon: "shield.fill", category: "Bọc thép"),
    SpawnerPreset(name: "Oppressor Mk II (Mô tô bay)", model: "oppressor2", icon: "bolt.car.fill", category: "Đặc biệt"),
    SpawnerPreset(name: "Trực thăng Buzzard Attack", model: "buzzard", icon: "airplane", category: "Máy bay"),
    SpawnerPreset(name: "Pegassi Bati 801", model: "bati", icon: "bicycle", category: "Mô tô"),
    SpawnerPreset(name: "Sanchez (Cào cào)", model: "sanchez", icon: "bicycle", category: "Mô tô"),
    SpawnerPreset(name: "Rhino Tank (Xe tăng)", model: "rhino", icon: "shield.fill", category: "Quân sự")
]

enum CheatInputMode: String, CaseIterable, Identifiable {
    case auto = "Tự động"
    case console = "Console (`)"
    case gamepad = "Gamepad"
    var id: String { rawValue }
}

enum CheatMenuTab: String, CaseIterable, Identifiable {
    case cheats = "Lệnh Cheat"
    case spawner = "🚗 Triệu hồi Xe"
    case skins = "🧍 Skin Ped"
    var id: String { rawValue }
}

final class CheatManager {
    static let shared = CheatManager()
    static var isApplying: Bool { PGIsCheatInProgress() }

    static func apply(code: String, mode: CheatInputMode = .console, completion: ((Bool) -> Void)? = nil) {
        if MugoatOnlineEnabled() {
            completion?(false)
            return
        }
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !trimmed.isEmpty else {
            completion?(false)
            return
        }
        trimmed.withCString { cStr in
            switch mode {
            case .auto, .console:
                PGApplyCheatConsole(cStr)
            case .gamepad:
                PGApplyCheatGamepad(cStr)
            }
        }
        DispatchQueue.main.async {
            completion?(true)
        }
    }
}

private enum NeonPalette {
    static let bg = Color(red: 0.027, green: 0.016, blue: 0.055)
    static let card = Color(red: 0.082, green: 0.039, blue: 0.137).opacity(0.86)
    static let cardElevated = Color(red: 0.118, green: 0.051, blue: 0.196).opacity(0.94)
    static let cyan = Color(red: 1.000, green: 0.302, blue: 0.651)
    static let purple = Color(red: 0.659, green: 0.333, blue: 0.969)
    static let emerald = Color(red: 0.204, green: 0.827, blue: 0.600)
    static let amber = Color(red: 0.984, green: 0.749, blue: 0.141)
    static let stroke = Color(red: 1.000, green: 0.302, blue: 0.651).opacity(0.28)
}

struct CheatMenuView: View {
    @Environment(\.dismiss) private var dismiss
    var engineRunning: Bool = true
    @State private var selectedTab: CheatMenuTab = .cheats
    @State private var selectedCategory: String = "Tất cả"
    @State private var customCode = ""
    @State private var customVehicleModel = ""
    @State private var customPedModel = ""
    @State private var searchText = ""
    @State private var inputMode: CheatInputMode = .console
    @State private var toastMessage: String?
    @State private var modVehicles: [String] = []
    @State private var modPeds: [String] = []
    @State private var neverWanted = PGGetNeverWanted()
    @State private var godMode = PGGetGodMode()
    let onApply: (String, CheatInputMode) -> Void
    var onSpawnVehicle: ((String) -> Void)? = nil
    var onSetPlayerSkin: ((String) -> Void)? = nil
    var onOpenMods: (() -> Void)? = nil
    var onOpenMapEditor: (() -> Void)? = nil

    private let categories = ["Tất cả", "Nhân vật", "Phương tiện", "Chiến đấu", "Thế giới"]

    private var filteredCheats: [CheatItem] {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        return CHEAT_LIST.filter { item in
            let matchCat = selectedCategory == "Tất cả" || item.category == selectedCategory
            let matchQ = q.isEmpty ||
                item.name.lowercased().contains(q) ||
                item.code.lowercased().contains(q) ||
                item.desc.lowercased().contains(q) ||
                item.category.lowercased().contains(q)
            return matchCat && matchQ
        }
    }

    private var filteredVehicles: [SpawnerPreset] {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return COMMON_VEHICLES }
        return COMMON_VEHICLES.filter {
            $0.name.lowercased().contains(q) ||
            $0.model.lowercased().contains(q) ||
            $0.category.lowercased().contains(q)
        }
    }

    private var filteredModVehicles: [String] {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return modVehicles }
        return modVehicles.filter { $0.lowercased().contains(q) }
    }

    private var filteredModPeds: [String] {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return modPeds }
        return modPeds.filter { $0.lowercased().contains(q) }
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [NeonPalette.bg, Color(red: 0.125, green: 0.028, blue: 0.180), NeonPalette.bg],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 10) {
                headerBar

                if MugoatOnlineEnabled() {
                    onlineWarningBanner
                }

                HStack(spacing: 12) {
                    leftSidebar
                    rightContentArea
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            let cat = ModRuntime.catalog(ModManagerViewController.modsDirectory, validateResources: false)
            modVehicles = cat.vehicleModels
            modPeds = cat.pedModels
            neverWanted = PGGetNeverWanted()
            godMode = PGGetGodMode()
        }
        .overlay(alignment: .bottom) {
            if let msg = toastMessage {
                Text(msg)
                    .font(.caption.bold())
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(NeonPalette.cardElevated)
                    .overlay(Capsule().stroke(NeonPalette.cyan.opacity(0.65), lineWidth: 1))
                    .clipShape(Capsule())
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.84), value: toastMessage)
        .animation(.easeOut(duration: 0.18), value: selectedTab)
        .animation(.easeOut(duration: 0.16), value: selectedCategory)
    }

    private var headerBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "bolt.shield.fill")
                    .font(.headline)
                    .foregroundColor(NeonPalette.cyan)
                VStack(alignment: .leading, spacing: 1) {
                    Text("SUBIN V · Trainer & Spawner")
                        .font(.subheadline.weight(.heavy))
                        .foregroundColor(.white)
                    Text(engineRunning ? L10n.text("Engine đang chạy · Tác động trực tiếp") : L10n.text("Chưa vào game · Xem trước danh sách"))
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.62))
                }
            }

            Spacer()

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundColor(NeonPalette.cyan)
                TextField(selectedTab == .spawner ? "Tìm xe / model..." : "Tìm cheat / mã...", text: $searchText)
                    .font(.caption)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.5))
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: 230)
            .background(NeonPalette.card)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(NeonPalette.stroke, lineWidth: 1))
            .cornerRadius(10)

            Button {
                dismiss()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "xmark")
                    Text(L10n.text("Đóng"))
                }
                .font(.caption.bold())
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(NeonPalette.card)
                .overlay(Capsule().stroke(NeonPalette.stroke, lineWidth: 1))
                .clipShape(Capsule())
            }
        }
    }

    private var onlineWarningBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.shield.fill")
                .foregroundColor(NeonPalette.amber)
            Text("Chế độ Cheat bị vô hiệu hóa khi chơi Online để đảm bảo công bằng.")
                .font(.caption)
                .foregroundColor(.white.opacity(0.85))
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(NeonPalette.amber.opacity(0.14))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(NeonPalette.amber.opacity(0.45), lineWidth: 1))
        .cornerRadius(10)
    }

    private var leftSidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Primary mode switcher
            ForEach(CheatMenuTab.allCases) { tab in
                let active = selectedTab == tab
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: tab == .cheats ? "sparkles" : "car.2.fill")
                            .font(.caption.bold())
                        Text(tab.rawValue)
                            .font(.caption.bold())
                        Spacer()
                    }
                    .foregroundColor(active ? Color(red: 0.070, green: 0.015, blue: 0.110) : .white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(active ? NeonPalette.cyan : NeonPalette.card)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(active ? NeonPalette.cyan : NeonPalette.stroke, lineWidth: 1))
                    .cornerRadius(10)
                }
            }

            if selectedTab == .cheats {
                Divider().background(Color.white.opacity(0.12))
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 5) {
                        ForEach(categories, id: \.self) { cat in
                            let selected = selectedCategory == cat
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(.easeOut(duration: 0.16)) {
                                    selectedCategory = cat
                                }
                            } label: {
                                HStack {
                                    Text(cat)
                                        .font(.caption.weight(selected ? .bold : .medium))
                                    Spacer()
                                }
                                .foregroundColor(selected ? NeonPalette.cyan : .white.opacity(0.72))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(selected ? NeonPalette.cyan.opacity(0.16) : Color.clear)
                                .cornerRadius(8)
                            }
                        }
                    }
                }
            } else {
                Spacer()
            }

            Button {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    onOpenMods?()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "folder.fill.badge.gearshape")
                        .foregroundColor(NeonPalette.amber)
                    Text("Quản lý Mod")
                        .font(.caption.bold())
                        .foregroundColor(.white)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(NeonPalette.card)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(NeonPalette.amber.opacity(0.45), lineWidth: 1))
                .cornerRadius(10)
            }

            // Quick 1-tap tactical shortcuts
            VStack(spacing: 5) {
                quickPill("Gỡ kẹt", code: "UNFREEZE", tint: NeonPalette.amber)
                quickPill("Xóa sao", code: "LAWYERUP", tint: NeonPalette.emerald)
                quickPill("Full máu", code: "TURTLE", tint: NeonPalette.purple)
            }
        }
        .frame(width: 158)
    }

    private func quickPill(_ title: String, code: String, tint: Color) -> some View {
        Button {
            apply(code)
        } label: {
            HStack {
                Text(title)
                    .font(.caption2.bold())
                Spacer()
                Text(code)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .opacity(0.75)
            }
            .foregroundColor(tint)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(tint.opacity(0.14))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(tint.opacity(0.38), lineWidth: 1))
            .cornerRadius(8)
        }
    }

    private var rightContentArea: some View {
        VStack(spacing: 10) {
            if selectedTab == .cheats {
                // Input mode + custom code row
                HStack(spacing: 8) {
                    Picker("Chế độ", selection: $inputMode) {
                        ForEach(CheatInputMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 250)

                    HStack(spacing: 6) {
                        TextField("Nhập mã (vd: PAINKILLER)", text: $customCode)
                            .font(.caption)
                            .textInputAutocapitalization(.characters)
                            .disableAutocorrection(true)
                        Button(L10n.text("Áp dụng")) {
                            let c = customCode.trimmingCharacters(in: .whitespaces).uppercased()
                            guard !c.isEmpty else { return }
                            apply(c, forcedMode: .console)
                        }
                        .font(.caption.bold())
                        .foregroundColor(Color(red: 0.070, green: 0.015, blue: 0.110))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(NeonPalette.cyan)
                        .cornerRadius(8)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(NeonPalette.card)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(NeonPalette.stroke, lineWidth: 1))
                    .cornerRadius(10)
                }

                // Tùy chỉnh Giờ nhanh (Time of Day)
                HStack(spacing: 6) {
                    Text("Giờ:")
                        .font(.caption.bold())
                        .foregroundColor(NeonPalette.cyan)
                    ForEach([(6, 0, "06:00 Sáng"), (12, 0, "12:00 Trưa"), (17, 30, "17:30 Chiều"), (22, 0, "22:00 Tối"), (2, 0, "02:00 Đêm")], id: \.2) { h, m, label in
                        Button(label) {
                            PGSetClockTime(Int32(h), Int32(m))
                            withAnimation { toastMessage = "Đã chỉnh giờ: \(label)" }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                                withAnimation { if toastMessage?.contains(label) == true { toastMessage = nil } }
                            }
                        }
                        .font(.caption2.bold())
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(NeonPalette.card)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(NeonPalette.cyan.opacity(0.35), lineWidth: 1))
                        .cornerRadius(8)
                    }
                    Spacer()
                }

                // Hack Tiền & Tele tới điểm đánh dấu (Waypoint)
                HStack(spacing: 8) {
                    Button {
                        PGAddStoryCash(10_000_000)
                        withAnimation { toastMessage = "Đã cộng +10.000.000$ cho 3 nhân vật!" }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                            withAnimation { if toastMessage?.contains("10.000.000$") == true { toastMessage = nil } }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "dollarsign.circle.fill")
                                .foregroundColor(NeonPalette.emerald)
                            Text("Hack +10.000.000$")
                                .font(.caption.bold())
                                .foregroundColor(.white)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(NeonPalette.card)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(NeonPalette.emerald.opacity(0.45), lineWidth: 1))
                        .cornerRadius(10)
                    }

                    Button {
                        PGTeleportToWaypoint()
                        dismiss()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "mappin.and.ellipse")
                                .foregroundColor(NeonPalette.amber)
                            Text("Tele tới Waypoint")
                                .font(.caption.bold())
                                .foregroundColor(.white)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(NeonPalette.card)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(NeonPalette.amber.opacity(0.45), lineWidth: 1))
                        .cornerRadius(10)
                    }
                }

                HStack(spacing: 8) {
                    Button {
                        PGClearWantedLevel()
                        withAnimation { toastMessage = "Đã xóa sạch sao truy nã!" }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                            withAnimation { if toastMessage?.contains("sao") == true { toastMessage = nil } }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "star.slash.fill")
                                .foregroundColor(NeonPalette.cyan)
                            Text("Xóa sao")
                                .font(.caption2.bold())
                                .foregroundColor(.white)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(NeonPalette.card)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(NeonPalette.cyan.opacity(0.45), lineWidth: 1))
                        .cornerRadius(10)
                    }

                    Button {
                        neverWanted.toggle()
                        PGSetNeverWanted(neverWanted)
                        withAnimation { toastMessage = neverWanted ? "Bật: Không bao giờ phạm tội!" : "Đã tắt Không bao giờ phạm tội" }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                            withAnimation { if toastMessage?.contains("phạm tội") == true { toastMessage = nil } }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: neverWanted ? "shield.checkered" : "shield")
                                .foregroundColor(neverWanted ? NeonPalette.emerald : .white.opacity(0.7))
                            Text(neverWanted ? "Không phạm tội: BẬT" : "Không phạm tội")
                                .font(.caption2.bold())
                                .foregroundColor(.white)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(neverWanted ? NeonPalette.emerald.opacity(0.22) : NeonPalette.card)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke((neverWanted ? NeonPalette.emerald : NeonPalette.purple).opacity(0.55), lineWidth: 1))
                        .cornerRadius(10)
                    }

                    Button {
                        godMode.toggle()
                        PGSetGodMode(godMode)
                        withAnimation { toastMessage = godMode ? "Bật: Bất tử lâu (God Mode)!" : "Đã tắt Bất tử lâu" }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                            withAnimation { if toastMessage?.contains("Bất tử") == true { toastMessage = nil } }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: godMode ? "bolt.shield.fill" : "heart.fill")
                                .foregroundColor(godMode ? NeonPalette.amber : .white.opacity(0.7))
                            Text(godMode ? "Bất tử lâu: BẬT" : "Bất tử lâu")
                                .font(.caption2.bold())
                                .foregroundColor(.white)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(godMode ? NeonPalette.amber.opacity(0.22) : NeonPalette.card)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke((godMode ? NeonPalette.amber : NeonPalette.purple).opacity(0.55), lineWidth: 1))
                        .cornerRadius(10)
                    }
                }

                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(filteredCheats) { item in
                            cheatCard(item)
                        }
                    }
                    .padding(.bottom, 10)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("📍 DỊCH CHUYỂN VỊ TRÍ TRÊN BẢN ĐỒ")
                            .font(.caption2.bold())
                            .foregroundColor(NeonPalette.cyan)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach([
                                ("Nhà Franklin", Float(-14.3), Float(-1441.2), Float(31.1)),
                                ("Sân bay LSIA", Float(-1037.7), Float(-2737.6), Float(20.2)),
                                ("Đỉnh Chiliad", Float(501.8), Float(5604.9), Float(797.9)),
                                ("Bãi biển", Float(-1384.0), Float(-1440.0), Float(4.0)),
                                ("Căn cứ Quân sự", Float(-2047.4), Float(3132.1), Float(32.8)),
                                ("Tháp Maze Bank", Float(-75.0), Float(-818.8), Float(326.2))
                            ], id: \.0) { loc in
                                Button {
                                    PGMapTeleportTo(loc.1, loc.2, loc.3)
                                    dismiss()
                                } label: {
                                    Text(loc.0)
                                        .font(.caption2.bold())
                                        .foregroundColor(.white)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(NeonPalette.card)
                                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(NeonPalette.stroke, lineWidth: 1))
                                        .cornerRadius(8)
                                }
                            }
                        }
                    }
                    .padding(.bottom, 10)
                }
            } else if selectedTab == .spawner {
                // Custom vehicle spawner input
                HStack(spacing: 8) {
                    TextField("Nhập model xe (vd: mbslk, sultan, t20, oppressor2)", text: $customVehicleModel)
                        .font(.caption)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(NeonPalette.card)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(NeonPalette.stroke, lineWidth: 1))
                        .cornerRadius(10)

                    Button("Triệu hồi") {
                        let m = customVehicleModel.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !m.isEmpty else { return }
                        spawnVehicle(m)
                    }
                    .font(.caption.bold())
                    .foregroundColor(Color(red: 0.070, green: 0.015, blue: 0.110))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(NeonPalette.emerald)
                    .cornerRadius(10)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if !filteredModVehicles.isEmpty {
                            Text("🌟 XE MOD DLC ĐÃ CÀI")
                                .font(.caption2.bold())
                                .foregroundColor(NeonPalette.amber)
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                                ForEach(filteredModVehicles, id: \.self) { model in
                                    vehicleCard(name: "Xe Mod: \(model.uppercased())", model: model, tag: "DLC RPF", icon: "star.fill", accent: NeonPalette.amber)
                                }
                            }
                        }

                        Text("🏎️ PHƯƠNG TIỆN PHỔ BIẾN")
                            .font(.caption2.bold())
                            .foregroundColor(NeonPalette.cyan)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach(filteredVehicles) { v in
                                vehicleCard(name: v.name, model: v.model, tag: v.category, icon: v.icon, accent: NeonPalette.cyan)
                            }
                        }
                    }
                    .padding(.bottom, 10)
                }
            } else {
                // Custom ped skin input
                HStack(spacing: 8) {
                    TextField("Nhập tên skin ped (vd: player_zero, s_m_y_cop_01, tên addon)", text: $customPedModel)
                        .font(.caption)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(NeonPalette.card)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(NeonPalette.stroke, lineWidth: 1))
                        .cornerRadius(10)

                    Button("Đổi Skin") {
                        let m = customPedModel.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !m.isEmpty else { return }
                        setPlayerSkin(m)
                    }
                    .font(.caption.bold())
                    .foregroundColor(Color(red: 0.070, green: 0.015, blue: 0.110))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(NeonPalette.purple)
                    .cornerRadius(10)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if !filteredModPeds.isEmpty {
                            Text("🌟 SKIN PED ADD-ON ĐÃ CÀI (DLC)")
                                .font(.caption2.bold())
                                .foregroundColor(NeonPalette.amber)
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                                ForEach(filteredModPeds, id: \.self) { model in
                                    pedCard(name: "Skin Mod: \(model.uppercased())", model: model, tag: "DLC PED", icon: "person.fill.badge.plus", accent: NeonPalette.amber)
                                }
                            }
                        }

                        Text("👤 NHÂN VẬT & SKIN PHỔ BIẾN")
                            .font(.caption2.bold())
                            .foregroundColor(NeonPalette.purple)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach([
                                ("Michael", "player_zero", "Chính"),
                                ("Franklin", "player_one", "Chính"),
                                ("Trevor", "player_two", "Chính"),
                                ("Cảnh sát LSPD", "s_m_y_cop_01", "NPC"),
                                ("Đặc nhiệm SWAT", "s_m_y_swat_01", "NPC"),
                                ("Juggernaut", "u_m_y_juggernaut_01", "Heavy")
                            ], id: \.1) { item in
                                pedCard(name: item.0, model: item.1, tag: item.2, icon: "person.fill", accent: NeonPalette.purple)
                            }
                        }
                    }
                    .padding(.bottom, 10)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func cheatCard(_ item: CheatItem) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(item.name)
                        .font(.caption.bold())
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(item.code)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(NeonPalette.cyan)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(NeonPalette.cyan.opacity(0.14))
                        .cornerRadius(4)
                }
                Text(item.desc)
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.62))
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            Button {
                apply(item.code)
            } label: {
                Text(L10n.text("Bật"))
                    .font(.caption2.bold())
                    .foregroundColor(Color(red: 0.070, green: 0.015, blue: 0.110))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(NeonPalette.cyan)
                    .cornerRadius(8)
            }
        }
        .padding(10)
        .background(NeonPalette.card)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(NeonPalette.stroke, lineWidth: 1))
        .cornerRadius(12)
    }

    private func vehicleCard(name: String, model: String, tag: String, icon: String, accent: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundColor(accent)
                .frame(width: 28, height: 28)
                .background(accent.opacity(0.14))
                .cornerRadius(8)

            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.caption.bold())
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text("\(model) · \(tag)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.white.opacity(0.6))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Button {
                spawnVehicle(model)
            } label: {
                Text("Gọi xe")
                    .font(.caption2.bold())
                    .foregroundColor(Color(red: 0.070, green: 0.015, blue: 0.110))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(accent)
                    .cornerRadius(8)
            }
        }
        .padding(10)
        .background(NeonPalette.card)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(accent.opacity(0.28), lineWidth: 1))
        .cornerRadius(12)
    }

    private func apply(_ code: String, forcedMode: CheatInputMode? = nil) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if MugoatOnlineEnabled() {
            withAnimation { toastMessage = "Không thể dùng cheat trong Multiplayer Online!" }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                withAnimation { toastMessage = nil }
            }
            return
        }
        if !engineRunning {
            withAnimation { toastMessage = "Game chưa chạy: \(code)" }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                withAnimation { toastMessage = nil }
            }
            return
        }
        let modeToUse = forcedMode ?? inputMode
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            onApply(code, modeToUse)
        }
    }

    private func spawnVehicle(_ model: String) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if MugoatOnlineEnabled() {
            withAnimation { toastMessage = "Không thể triệu hồi xe bằng cheat trong Online!" }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                withAnimation { toastMessage = nil }
            }
            return
        }
        var clean = model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if clean == "mbs1k" { clean = "mbslk" }
        guard !clean.isEmpty else { return }
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            onSpawnVehicle?(clean)
        }
    }

    private func pedCard(name: String, model: String, tag: String, icon: String, accent: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundColor(accent)
                .frame(width: 24, height: 24)
                .background(accent.opacity(0.16))
                .cornerRadius(6)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.caption.bold())
                    .foregroundColor(.white)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text(model)
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.60))
                    Text("• \(tag)")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(accent.opacity(0.9))
                }
            }
            Spacer(minLength: 4)
            Button {
                setPlayerSkin(model)
            } label: {
                Text("Đổi Skin")
                    .font(.caption2.bold())
                    .foregroundColor(Color(red: 0.070, green: 0.015, blue: 0.110))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(accent)
                    .cornerRadius(8)
            }
        }
        .padding(10)
        .background(NeonPalette.card)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(accent.opacity(0.28), lineWidth: 1))
        .cornerRadius(12)
    }

    private func setPlayerSkin(_ model: String) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if MugoatOnlineEnabled() {
            withAnimation { toastMessage = "Không thể đổi skin trong Multiplayer Online!" }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                withAnimation { toastMessage = nil }
            }
            return
        }
        let clean = model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !clean.isEmpty else { return }
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            onSetPlayerSkin?(clean)
        }
    }
}
