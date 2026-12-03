import UIKit
import UniformTypeIdentifiers

/// Native Map Editor & XML Map Loader/Unloader for SUBIN V:
/// Imports `.xml` maps (Map Editor & Menyoo formats without requiring ScriptHookV/SHVDN/NativeUI/LemonUI),
/// spawns/unloads map entities cleanly, teleports to map areas, and lets players place/edit/save props in-game.
final class MapEditorViewController: UITableViewController, UIDocumentPickerDelegate {
    private let engineRunning: Bool
    private var maps: [ParsedMapDocument] = []
    private var editorHistory: [MapEntityItem] = []
    private var statusTimer: Timer?
    private var lastTeleportTarget: (x: Float, y: Float, z: Float)?

    private let quickProps: [(title: String, model: String)] = [
        ("Dốc Stunt Nhảy Cao (Stunt Ramp)", "stt_prop_ramp_jump_l"),
        ("Đường Đua Thẳng (Stunt Track)", "stt_prop_stunt_track_straight"),
        ("Container Thép (Container)", "prop_contr_03b_ld"),
        ("Sân Khấu / Bục Đèn Neon", "ba_prop_battle_lights_wall_l_a"),
        ("Bàn DJ Club", "ba_prop_battle_dj_stand"),
        ("Hàng Rào Sắt (Barrier)", "prop_barrier_work05"),
        ("Bàn Tiệc & Ghế Pool", "prop_patio_lounger1"),
        ("Trực Thăng Buzzard", "buzzard"),
        ("Siêu Xe Adder", "adder")
    ]

    init(engineRunning: Bool) {
        self.engineRunning = engineRunning
        super.init(style: .insetGrouped)
        title = L10n.text("Map Editor & Mod Map (.xml)")
        overrideUserInterfaceStyle = .dark
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        if navigationController?.viewControllers.first === self {
            navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in
                self?.dismiss(animated: true)
            })
        }
        tableView.backgroundView = Theme.dimmedBackdrop(image: "SettingsBackground")
        tableView.separatorColor = UIColor(white: 1, alpha: 0.1)
        tableView.tintColor = Theme.accent
        refreshControl = UIRefreshControl()
        refreshControl?.addAction(UIAction { [weak self] _ in self?.reloadMaps() }, for: .valueChanged)
        reloadMaps()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        statusTimer?.invalidate()
        statusTimer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.tableView.reloadRows(at: [IndexPath(row: 1, section: 0), IndexPath(row: 0, section: 2)], with: .none)
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        statusTimer?.invalidate()
        statusTimer = nil
    }

    private func reloadMaps() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let scanned = MapXMLStore.scanMaps()
            DispatchQueue.main.async {
                guard let self else { return }
                self.maps = scanned
                if let active = MapXMLStore.activeMapName,
                   let match = scanned.first(where: { $0.name == active }),
                   let tp = match.teleportTarget {
                    self.lastTeleportTarget = tp
                } else if self.lastTeleportTarget == nil, let first = scanned.first?.teleportTarget {
                    self.lastTeleportTarget = first
                }
                self.tableView.reloadData()
                self.refreshControl?.endRefreshing()
            }
        }
    }

    // MARK: - Table view data source

    override func numberOfSections(in tableView: UITableView) -> Int { 3 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: return 4
        case 1: return max(1, maps.count)
        case 2: return 5 + quickProps.count
        default: return 0
        }
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0: return L10n.text("Quản lý Map XML (Không cần ScriptHookV / NativeUI)")
        case 1: return L10n.text("Bản đồ .xml đã cài") + " · \(maps.count)"
        case 2: return L10n.text("In-Game Map Editor (Tự xây & Lưu Map)")
        default: return nil
        }
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch section {
        case 0:
            return L10n.text("Hỗ trợ trực tiếp file .xml chuẩn Map Editor & Menyoo Spooner (hoặc file .zip chứa .xml). Bấm 'Gỡ Map đang nạp' để xóa sạch toàn bộ vật thể map bất cứ lúc nào.")
        case 2:
            return L10n.text("Đặt Prop/Xe/Ped ngay trước mặt nhân vật, tinh chỉnh tọa độ/góc xoay rồi lưu thành file .xml vào SUBIN V/mods/maps/.")
        default:
            return nil
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "mapCell") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "mapCell")
        cell.accessoryType = .none
        cell.accessoryView = nil
        cell.selectionStyle = .default
        cell.backgroundColor = Theme.rowBackground
        cell.textLabel?.textColor = Theme.text
        cell.detailTextLabel?.textColor = Theme.secondaryText
        cell.detailTextLabel?.numberOfLines = 2

        let st = PGMapGetStatus()

        switch indexPath.section {
        case 0:
            switch indexPath.row {
            case 0:
                cell.textLabel?.text = L10n.text("Nhập Map .xml hoặc .zip từ GTA5-Mods…")
                cell.detailTextLabel?.text = L10n.text("Tự nhận Map Editor XML & Menyoo XML vào thư mục mods/maps")
                cell.imageView?.image = UIImage(systemName: "map.fill")
                cell.imageView?.tintColor = Theme.accent
                cell.accessoryType = .disclosureIndicator
            case 1:
                cell.selectionStyle = .none
                cell.textLabel?.text = L10n.text("Trạng thái Map trong Game")
                if !engineRunning {
                    cell.detailTextLabel?.text = L10n.text("Chưa vào game · Bật 'Tự động nạp' ở map bên dưới hoặc vào game trước")
                } else if st.state == 1 {
                    cell.detailTextLabel?.text = "Đang nạp '\(MapXMLStore.activeMapName ?? "Map")': \(st.spawned)/\(st.total) vật thể (bỏ qua \(st.skipped))"
                } else if st.activeEntities > 0 {
                    cell.detailTextLabel?.text = "Đang bật '\(MapXMLStore.activeMapName ?? "Custom")': \(st.activeEntities) vật thể trong thế giới"
                } else {
                    cell.detailTextLabel?.text = L10n.text("Chưa có map nào được nạp trong thế giới")
                }
                cell.imageView?.image = UIImage(systemName: st.activeEntities > 0 ? "checkmark.circle.fill" : "circle.dashed")
                cell.imageView?.tintColor = st.activeEntities > 0 ? Theme.ok : Theme.secondaryText
            case 2:
                cell.textLabel?.text = L10n.text("Gỡ Map đang nạp khỏi Game (Unload)")
                cell.textLabel?.textColor = st.activeEntities > 0 ? Theme.problem : Theme.text
                cell.detailTextLabel?.text = st.activeEntities > 0
                    ? String(format: L10n.text("Xóa ngay %d vật thể/xe/ped đã spawn để trả lại map gốc"), st.activeEntities)
                    : L10n.text("Dọn sạch mọi vật thể map đã spawn nếu bạn không cần dùng nữa")
                cell.imageView?.image = UIImage(systemName: "trash.slash.fill")
                cell.imageView?.tintColor = Theme.problem
            default:
                cell.textLabel?.text = L10n.text("Dịch chuyển tới vị trí Map")
                cell.detailTextLabel?.text = lastTeleportTarget.map {
                    String(format: "Tọa độ (%.1f, %.1f, %.1f)", $0.x, $0.y, $0.z)
                } ?? L10n.text("Chọn hoặc nạp một bản đồ .xml để lấy tọa độ")
                cell.imageView?.image = UIImage(systemName: "location.fill")
                cell.imageView?.tintColor = Theme.neonPurple
                cell.accessoryType = .disclosureIndicator
            }

        case 1:
            if maps.isEmpty {
                cell.selectionStyle = .none
                cell.textLabel?.text = L10n.text("Chưa có Map .xml nào")
                cell.detailTextLabel?.text = L10n.text("Bấm 'Nhập Map .xml hoặc .zip' ở trên hoặc chép vào SUBIN V/mods/maps/")
                cell.imageView?.image = UIImage(systemName: "doc.text.magnifyingglass")
                cell.imageView?.tintColor = Theme.secondaryText
            } else {
                let doc = maps[indexPath.row]
                let rel = MapXMLStore.relativePath(of: doc.url)
                let isAuto = MapXMLStore.autoLoadRelativePath == rel
                let isActive = (MapXMLStore.activeMapName == doc.name && st.activeEntities > 0)
                var flags: [String] = []
                if isActive { flags.append("Đang chạy") }
                if isAuto { flags.append("Tự nạp") }
                if !doc.isEnabled { flags.append("Đã tắt") }
                let flagSuffix = flags.isEmpty ? "" : " · " + flags.joined(separator: ", ")
                cell.textLabel?.text = doc.name + flagSuffix
                cell.detailTextLabel?.text = "\(doc.formatName) · \(doc.propCount) Prop · \(doc.vehicleCount) Xe · \(doc.pedCount) Ped"
                cell.imageView?.image = UIImage(systemName: doc.isEnabled ? (isActive ? "sparkles.rectangle.stack.fill" : "map") : "xmark.circle")
                cell.imageView?.tintColor = !doc.isEnabled ? .systemGray : (isActive ? Theme.ok : (isAuto ? .systemYellow : Theme.accent))
                cell.accessoryType = .detailButton
            }

        case 2:
            switch indexPath.row {
            case 0:
                cell.selectionStyle = .none
                cell.textLabel?.text = st.lastEditedHandle != 0
                    ? String(format: L10n.text("Đang chọn vật thể #%d"), st.lastEditedHandle)
                    : L10n.text("Chưa chọn vật thể (hãy đặt mới bên dưới)")
                cell.detailTextLabel?.text = st.lastEditedHandle != 0
                    ? String(format: "Pos (%.2f, %.2f, %.2f) · Rot %.0f° · %@", st.lastX, st.lastY, st.lastZ, st.lastRZ, st.lastFrozen ? "Đang Freeze" : "Tự do")
                    : L10n.text("Mỗi vật thể đặt mới sẽ tự được chọn để tinh chỉnh vị trí")
                cell.imageView?.image = UIImage(systemName: "cube.transparent.fill")
                cell.imageView?.tintColor = Theme.neonPurple
            case 1:
                cell.textLabel?.text = L10n.text("Đặt Prop / Xe / Ped theo tên hoặc Hash…")
                cell.detailTextLabel?.text = L10n.text("Nhập tên model (vd: prop_bench_01a, adder) hoặc mã hash")
                cell.imageView?.image = UIImage(systemName: "plus.square.fill.on.square.fill")
                cell.imageView?.tintColor = Theme.accent
                cell.accessoryType = .disclosureIndicator
            case 2:
                cell.textLabel?.text = L10n.text("Di chuyển / Xoay / Đóng băng / Xóa vật thể đang chọn…")
                cell.detailTextLabel?.text = L10n.text("Mở bảng chỉnh X/Y/Z, Xoay 15°/45°, Đặt sát đất hoặc Xóa")
                cell.imageView?.image = UIImage(systemName: "move.3d")
                cell.imageView?.tintColor = Theme.accent
                cell.accessoryType = .disclosureIndicator
            case 3:
                cell.textLabel?.text = L10n.text("Lưu các vật thể đã đặt ra file .xml")
                cell.detailTextLabel?.text = String(format: L10n.text("Đã đặt %d vật thể trong phiên này · Xuất chuẩn Map Editor .xml"), editorHistory.count)
                cell.imageView?.image = UIImage(systemName: "square.and.arrow.down.on.square")
                cell.imageView?.tintColor = Theme.ok
                cell.accessoryType = .disclosureIndicator
            case 4:
                cell.textLabel?.text = L10n.text("Xóa vật thể đang chọn")
                cell.textLabel?.textColor = Theme.problem
                cell.detailTextLabel?.text = L10n.text("Gỡ bỏ ngay vật thể vừa đặt khỏi thế giới")
                cell.imageView?.image = UIImage(systemName: "xmark.bin.fill")
                cell.imageView?.tintColor = Theme.problem
            default:
                let p = quickProps[indexPath.row - 5]
                cell.textLabel?.text = p.title
                cell.detailTextLabel?.text = "Model: \(p.model) · " + L10n.text("Bấm để đặt trước mặt")
                cell.imageView?.image = UIImage(systemName: "cube.fill")
                cell.imageView?.tintColor = Theme.softPink
            }

        default:
            break
        }
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)

        switch indexPath.section {
        case 0:
            if indexPath.row == 0 { pickMapFile() }
            else if indexPath.row == 2 {
                guard engineRunning else {
                    showAlert(L10n.text("Chưa vào game"), L10n.text("Không có vật thể nào đang chạy."))
                    return
                }
                MapXMLStore.unloadFromEngine()
                editorHistory.removeAll()
                tableView.reloadData()
                showAlert(L10n.text("Đã gỡ Map"), L10n.text("Đang xóa sạch toàn bộ Prop, Xe và Ped của Map khỏi thế giới."))
            } else if indexPath.row == 3 {
                guard engineRunning else {
                    showAlert(L10n.text("Chưa vào game"), L10n.text("Vui lòng vào game trước khi dịch chuyển."))
                    return
                }
                guard let tp = lastTeleportTarget else {
                    showAlert(L10n.text("Chưa có tọa độ"), L10n.text("Hãy chọn hoặc nạp một bản đồ .xml trước."))
                    return
                }
                PGMapTeleportTo(tp.x, tp.y, tp.z)
                dismiss(animated: true)
            }

        case 1:
            guard !maps.isEmpty, indexPath.row < maps.count else { return }
            showMapActions(for: maps[indexPath.row], cell: tableView.cellForRow(at: indexPath))

        case 2:
            if indexPath.row == 1 { promptCustomEditorSpawn() }
            else if indexPath.row == 2 { promptEditControls() }
            else if indexPath.row == 3 { promptSaveMap() }
            else if indexPath.row == 4 {
                guard engineRunning else { return }
                if PGMapEditLastEntity(0, 0, 0, 0, 0, 0, -1, false, true) {
                    if !editorHistory.isEmpty { editorHistory.removeLast() }
                    tableView.reloadSections([0, 2], with: .none)
                }
            } else if indexPath.row >= 5 {
                let item = quickProps[indexPath.row - 5]
                let kind: MapEntityItem.Kind = (item.model == "buzzard" || item.model == "adder") ? .vehicle : .prop
                spawnEditorModel(item.model, kind: kind)
            }

        default:
            break
        }
    }

    // MARK: - Map Actions & Removal

    private func showMapActions(for doc: ParsedMapDocument, cell: UITableViewCell?) {
        let rel = MapXMLStore.relativePath(of: doc.url)
        let isAuto = MapXMLStore.autoLoadRelativePath == rel
        let sheet = UIAlertController(
            title: doc.name,
            message: "\(doc.formatName) · \(doc.propCount) Prop · \(doc.vehicleCount) Xe · \(doc.pedCount) Ped",
            preferredStyle: .actionSheet
        )
        if doc.isEnabled {
            sheet.addAction(UIAlertAction(title: L10n.text("Nạp Map này vào Game"), style: .default) { [weak self] _ in
                guard let self else { return }
                guard self.engineRunning else {
                    self.showAlert(L10n.text("Chưa vào game"), L10n.text("Hãy bấm Vào game trước rồi nạp Map, hoặc bật 'Tự nạp khi vào game'."))
                    return
                }
                self.lastTeleportTarget = doc.teleportTarget
                if MapXMLStore.loadIntoEngine(doc, teleportOnFinish: true) {
                    self.dismiss(animated: true)
                } else {
                    self.showAlert(L10n.text("Không nạp được Map"), L10n.text("Tệp .xml không chứa vật thể hợp lệ."))
                }
            })
            if let tp = doc.teleportTarget {
                sheet.addAction(UIAlertAction(title: L10n.text("Dịch chuyển tới Map"), style: .default) { [weak self] _ in
                    guard let self else { return }
                    guard self.engineRunning else {
                        self.showAlert(L10n.text("Chưa vào game"), L10n.text("Hãy vào game trước khi dịch chuyển."))
                        return
                    }
                    self.lastTeleportTarget = tp
                    PGMapTeleportTo(tp.x, tp.y, tp.z)
                    self.dismiss(animated: true)
                })
            }
            sheet.addAction(UIAlertAction(
                title: isAuto ? L10n.text("Tắt tự động nạp khi vào game") : L10n.text("Tự động nạp Map này khi vào game"),
                style: .default
            ) { [weak self] _ in
                MapXMLStore.autoLoadRelativePath = isAuto ? nil : rel
                self?.tableView.reloadData()
            })
        }

        if engineRunning && MapXMLStore.activeMapName == doc.name && PGMapGetStatus().activeEntities > 0 {
            sheet.addAction(UIAlertAction(title: L10n.text("Gỡ khỏi Game (Unload)"), style: .destructive) { [weak self] _ in
                MapXMLStore.unloadFromEngine()
                self?.tableView.reloadData()
            })
        }

        sheet.addAction(UIAlertAction(title: doc.isEnabled ? L10n.text("Tắt Map này (.disabled)") : L10n.text("Bật lại Map này"), style: .default) { [weak self] _ in
            let fm = FileManager.default
            let nextURL = doc.isEnabled ? doc.url.appendingPathExtension("disabled") : doc.url.deletingPathExtension()
            try? fm.moveItem(at: doc.url, to: nextURL)
            if !doc.isEnabled == false && isAuto { MapXMLStore.autoLoadRelativePath = nil }
            if MapXMLStore.activeMapName == doc.name { MapXMLStore.unloadFromEngine() }
            self?.reloadMaps()
        })

        sheet.addAction(UIAlertAction(title: L10n.text("Gỡ & Xóa file Map .xml vĩnh viễn"), style: .destructive) { [weak self] _ in
            if MapXMLStore.activeMapName == doc.name { MapXMLStore.unloadFromEngine() }
            if isAuto { MapXMLStore.autoLoadRelativePath = nil }
            try? FileManager.default.removeItem(at: doc.url)
            self?.reloadMaps()
        })

        sheet.addAction(UIAlertAction(title: L10n.text("Đóng"), style: .cancel))
        if let cell { sheet.popoverPresentationController?.sourceView = cell }
        present(sheet, animated: true)
    }

    // MARK: - Import Map XML / ZIP

    private func pickMapFile() {
        let exts = ["xml", "zip", "rar", "tar", "gz"]
        let types = exts.map { UTType(filenameExtension: $0) ?? UTType(importedAs: "vn.iosvn.mugoat.map.\($0)", conformingTo: .data) }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.delegate = self
        picker.allowsMultipleSelection = true
        present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        let mapsDir = MapXMLStore.mapsDirectory
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.color = Theme.accent
        spinner.startAnimating()
        navigationItem.leftBarButtonItem = UIBarButtonItem(customView: spinner)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let fm = FileManager.default
            var importedMaps = 0
            var skipped: [String] = []

            for url in urls {
                let ext = url.pathExtension.lowercased()
                if ext == "xml" {
                    if MapXMLStore.isSupportedMapXML(at: url) {
                        let dst = mapsDir.appendingPathComponent(url.lastPathComponent)
                        try? fm.removeItem(at: dst)
                        if (try? fm.copyItem(at: url, to: dst)) != nil { importedMaps += 1 }
                        else { skipped.append(url.lastPathComponent) }
                    } else {
                        skipped.append("\(url.lastPathComponent): không phải định dạng Map Editor / Menyoo XML")
                    }
                } else if ["zip", "rar", "tar", "gz"].contains(ext) {
                    let staging = fm.temporaryDirectory.appendingPathComponent("subin-map-" + UUID().uuidString)
                    try? fm.createDirectory(at: staging, withIntermediateDirectories: true)
                    let count = gi_extract_archive(url.path, staging.path)
                    if count > 0, let en = fm.enumerator(at: staging, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
                        var foundInArchive = 0
                        for case let f as URL in en {
                            guard (try? f.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
                                  f.pathExtension.lowercased() == "xml",
                                  MapXMLStore.isSupportedMapXML(at: f) else { continue }
                            let dst = mapsDir.appendingPathComponent(f.lastPathComponent)
                            try? fm.removeItem(at: dst)
                            if (try? fm.copyItem(at: f, to: dst)) != nil {
                                importedMaps += 1
                                foundInArchive += 1
                            }
                        }
                        if foundInArchive == 0 {
                            skipped.append("\(url.lastPathComponent): không tìm thấy file Map .xml bên trong")
                        }
                    } else {
                        skipped.append(url.lastPathComponent)
                    }
                    try? fm.removeItem(at: staging)
                } else {
                    skipped.append(url.lastPathComponent)
                }
            }

            DispatchQueue.main.async {
                guard let self else { return }
                self.navigationItem.leftBarButtonItem = nil
                self.reloadMaps()
                var msg = ""
                if importedMaps > 0 {
                    msg += String(format: L10n.text("Đã nhập %d bản đồ .xml vào SUBIN V/mods/maps."), importedMaps)
                }
                if !skipped.isEmpty {
                    if !msg.isEmpty { msg += "\n\n" }
                    msg += L10n.text("Bỏ qua:") + "\n" + skipped.joined(separator: "\n")
                }
                if !msg.isEmpty { self.showAlert(L10n.text("Kết quả nhập Map"), msg) }
            }
        }
    }

    // MARK: - In-Game Map Editor Helpers

    private func spawnEditorModel(_ rawModel: String, kind: MapEntityItem.Kind) {
        guard engineRunning else {
            showAlert(L10n.text("Chưa vào game"), L10n.text("Vui lòng vào game trước khi đặt vật thể Map Editor."))
            return
        }
        guard let hash = MapXMLStore.parseHash(rawModel), hash != 0 else { return }
        var item = MapEntityItem(kind: kind, modelName: rawModel, modelHash: hash, frozen: kind == .prop, dynamic: kind != .prop)
        var px: Float = 0, py: Float = 0, pz: Float = 0, hdg: Float = 0
        if PGGetPlayerPosition(&px, &py, &pz, &hdg) {
            let rad = hdg * 0.0174532925
            item.x = px - sinf(rad) * 4.0
            item.y = py + cosf(rad) * 4.0
            item.z = pz
            item.rz = hdg
        }
        var cSpec = item.toCSpec()
        let ok = withUnsafePointer(to: &cSpec) { ptr in
            PGMapSpawnEditorItem(ptr, true, 4.0)
        }
        if ok {
            editorHistory.append(item)
            tableView.reloadSections([0, 2], with: .none)
        } else {
            showAlert(L10n.text("Đang xử lý"), L10n.text("Vui lòng đợi vật thể trước hoàn tất rồi đặt tiếp."))
        }
    }

    private func promptCustomEditorSpawn() {
        let alert = UIAlertController(
            title: L10n.text("Đặt Prop / Xe / Ped"),
            message: L10n.text("Nhập tên Model (vd: stt_prop_ramp_jump_l, sultan, s_m_m_security_01) hoặc mã Hash:"),
            preferredStyle: .alert
        )
        alert.addTextField { tf in
            tf.placeholder = "stt_prop_ramp_jump_l"
            tf.autocapitalizationType = .none
            tf.autocorrectionType = .no
        }
        alert.addAction(UIAlertAction(title: L10n.text("Đặt Prop"), style: .default) { [weak self, weak alert] _ in
            if let text = alert?.textFields?.first?.text { self?.spawnEditorModel(text, kind: .prop) }
        })
        alert.addAction(UIAlertAction(title: L10n.text("Đặt Xe"), style: .default) { [weak self, weak alert] _ in
            if let text = alert?.textFields?.first?.text { self?.spawnEditorModel(text, kind: .vehicle) }
        })
        alert.addAction(UIAlertAction(title: L10n.text("Đặt Ped"), style: .default) { [weak self, weak alert] _ in
            if let text = alert?.textFields?.first?.text { self?.spawnEditorModel(text, kind: .ped) }
        })
        alert.addAction(UIAlertAction(title: L10n.text("Hủy"), style: .cancel))
        present(alert, animated: true)
    }

    private func promptEditControls() {
        guard engineRunning else {
            showAlert(L10n.text("Chưa vào game"), L10n.text("Hãy vào game và đặt ít nhất 1 vật thể trước."))
            return
        }
        let st = PGMapGetStatus()
        guard st.lastEditedHandle != 0 else {
            showAlert(L10n.text("Chưa có vật thể"), L10n.text("Hãy đặt 1 Prop/Xe/Ped trước khi tinh chỉnh."))
            return
        }
        let sheet = UIAlertController(
            title: "Chỉnh vật thể #\(st.lastEditedHandle)",
            message: String(format: "Pos (%.2f, %.2f, %.2f) · Yaw %.0f°", st.lastX, st.lastY, st.lastZ, st.lastRZ),
            preferredStyle: .actionSheet
        )
        let actions: [(String, Float, Float, Float, Float, Int32, Bool, Bool)] = [
            ("Nâng lên (+0.5m Z)", 0, 0, 0.5, 0, -1, false, false),
            ("Hạ xuống (-0.5m Z)", 0, 0, -0.5, 0, -1, false, false),
            ("Dịch Đông (+1m X)", 1.0, 0, 0, 0, -1, false, false),
            ("Dịch Tây (-1m X)", -1.0, 0, 0, 0, -1, false, false),
            ("Dịch Bắc (+1m Y)", 0, 1.0, 0, 0, -1, false, false),
            ("Dịch Nam (-1m Y)", 0, -1.0, 0, 0, -1, false, false),
            ("Xoay Phải (+15°)", 0, 0, 0, 15, -1, false, false),
            ("Xoay Trái (-15°)", 0, 0, 0, -15, -1, false, false),
            ("Đặt sát mặt đất", 0, 0, 0, 0, -1, true, false),
            (st.lastFrozen ? "Bỏ đóng băng (Tự do)" : "Đóng băng vị trí (Freeze)", 0, 0, 0, 0, st.lastFrozen ? 0 : 1, false, false)
        ]
        for (label, dx, dy, dz, drz, frz, ground, del) in actions {
            sheet.addAction(UIAlertAction(title: label, style: .default) { [weak self] _ in
                _ = PGMapEditLastEntity(dx, dy, dz, 0, 0, drz, frz, ground, del)
                if let self, !self.editorHistory.isEmpty {
                    var last = self.editorHistory.removeLast()
                    last.x += dx; last.y += dy; last.z += dz; last.rz += drz
                    if frz >= 0 { last.frozen = (frz != 0) }
                    self.editorHistory.append(last)
                }
                self?.tableView.reloadSections([2], with: .none)
            })
        }
        sheet.addAction(UIAlertAction(title: L10n.text("Đóng"), style: .cancel))
        sheet.popoverPresentationController?.sourceView = view
        present(sheet, animated: true)
    }

    private func promptSaveMap() {
        guard !editorHistory.isEmpty else {
            showAlert(L10n.text("Chưa có vật thể"), L10n.text("Hãy đặt ít nhất 1 Prop/Xe/Ped bằng Map Editor trước khi lưu."))
            return
        }
        let alert = UIAlertController(
            title: L10n.text("Lưu Map Editor (.xml)"),
            message: L10n.text("Nhập tên bản đồ để lưu vào SUBIN V/mods/maps/:"),
            preferredStyle: .alert
        )
        alert.addTextField { tf in
            tf.placeholder = "MyCustomMap"
        }
        alert.addAction(UIAlertAction(title: L10n.text("Lưu .xml"), style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            let name = alert?.textFields?.first?.text ?? "MyCustomMap"
            do {
                let url = try MapXMLStore.saveMapXML(named: name, items: self.editorHistory)
                self.reloadMaps()
                self.showAlert(L10n.text("Đã lưu Map"), "Đã lưu \(url.lastPathComponent) (\(self.editorHistory.count) vật thể).")
            } catch {
                self.showAlert(L10n.text("Lỗi lưu Map"), error.localizedDescription)
            }
        })
        alert.addAction(UIAlertAction(title: L10n.text("Hủy"), style: .cancel))
        present(alert, animated: true)
    }

    private func showAlert(_ title: String, _ message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}
