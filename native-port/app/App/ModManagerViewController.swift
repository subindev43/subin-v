import UIKit
import UniformTypeIdentifiers

/// Dedicated Mod Manager screen: manage installed mods, import mod archives/files (.zip, .rpf, .meta, .asi),
/// and spawn installed add-on/DLC vehicles and iconic GTA V vehicles directly into the game.
final class ModManagerViewController: UITableViewController, UIDocumentPickerDelegate {
    private let engineRunning: Bool
    private let fileManager = FileManager.default
    private var modFiles: [ModFile] = []
    private var dlcCatalog: ModRuntime.Catalog = ModRuntime.Catalog()
    private var looseOverrideCount = 0
    private var storeMods: [StoreMod] = []
    private var storeLoading = false
    /// Set by the game screen: spawns through it (with progress and failure messages on the game view).
    var spawnHandler: ((String) -> Void)?

    typealias ModFile = ModFiles.Entry

    private let defaultVehicles: [(name: String, model: String, icon: String)] = [
        ("Karin Sultan (4 cửa)", "sultan", "car.fill"),
        ("Trực thăng Buzzard Attack", "buzzard", "airplane"),
        ("Mô tô bay Oppressor Mk II", "oppressor2", "bolt.car.fill"),
        ("Siêu xe Truffade Adder", "adder", "car.side.fill"),
        ("Mô tô Pegassi Bati 801", "bati", "bicycle")
    ]

    /// The dedicated mods directory: Files › On My iPhone › SUBIN V › mods
    static var modsDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = docs.appendingPathComponent("mods")
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }

    init(engineRunning: Bool) {
        self.engineRunning = engineRunning
        super.init(style: .insetGrouped)
        title = L10n.text("Quản lý Mod")
        overrideUserInterfaceStyle = .dark
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in
            self?.dismiss(animated: true)
        })
        tableView.backgroundView = Theme.dimmedBackdrop(image: "SettingsBackground")
        tableView.separatorColor = UIColor(white: 1, alpha: 0.1)
        tableView.tintColor = Theme.accent
        refreshControl = UIRefreshControl()
        refreshControl?.addAction(UIAction { [weak self] _ in self?.scanMods() }, for: .valueChanged)
        _ = Self.modsDirectory
        scanMods()
    }

    private func scanMods() {
        let modsDir = Self.modsDirectory
        let manifestURL = Bundle.main.url(forResource: "manifest", withExtension: "json")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let files = ModFiles.scan(modsDir)
            var cat = ModRuntime.catalog(modsDir)
            let loose: Int
            if let manifestURL {
                let preview = ModRuntime.previewCounts(baseManifest: manifestURL, mods: modsDir)
                loose = preview.loose
                for w in preview.warnings where !cat.problems.contains(w) {
                    cat.problems.append(w)
                }
            } else {
                loose = 0
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.modFiles = files
                self.dlcCatalog = cat
                self.looseOverrideCount = loose
                self.tableView.reloadData()
                self.refreshControl?.endRefreshing()
            }
        }
    }

    // MARK: - Table view data source

    override func numberOfSections(in tableView: UITableView) -> Int { 5 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: return 5
        case 1: return max(1, modFiles.count)
        case 2: return 1 + dlcCatalog.vehicleModels.count + defaultVehicles.count
        case 3: return 1 + dlcCatalog.pedModels.count
        case 4: return max(1, storeMods.count)
        default: return 0
        }
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0: return L10n.text("Cài đặt & Tệp Mod")
        case 1: return L10n.text("Danh sách Mod đã cài") + " · \(modFiles.count)"
        case 2: return L10n.text("Gọi xe & Xe Mod")
        case 3: return L10n.text("Đổi Skin Ped Add-on") + " · \(dlcCatalog.pedModels.count)"
        case 4: return "Mod Store · MLO Legacy"
        default: return nil
        }
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch section {
        case 0:
            return L10n.text("Chép tệp mod (.rpf, .meta, .yft, .ytd) vào Tệp › Trên iPhone › SUBIN V › mods. Với tệp nén, bấm Nhập Mod để giải nén. Tệp hướng dẫn .txt không được tính là mod.")
        case 2:
            return L10n.text("Bấm vào phương tiện để triệu hồi ngay trước mặt nhân vật. Có thể nhập tên model bất kỳ từ bản mod hoặc GTA V gốc.")
        case 3:
            return L10n.text("Bấm vào skin ped add-on từ dlc.rpf hoặc nhập tên model ped (vd: player_zero, s_m_y_cop_01, hoặc tên skin mod) để đổi ngoại hình nhân vật.")
        default: return nil
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "modCell") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "modCell")
        cell.accessoryType = .none
        cell.accessoryView = nil
        cell.selectionStyle = .default
        cell.backgroundColor = Theme.rowBackground
        cell.textLabel?.textColor = Theme.text
        cell.detailTextLabel?.textColor = Theme.secondaryText
        cell.detailTextLabel?.numberOfLines = 2

        switch indexPath.section {
        case 0:
            if indexPath.row == 3 {
                let hasIssues = !dlcCatalog.problems.isEmpty
                cell.textLabel?.text = hasIssues ? L10n.text("Trạng thái nạp Mod (Có cảnh báo)") : L10n.text("Trạng thái nạp Mod")
                let status = "\(dlcCatalog.packs.count) gói DLC · \(dlcCatalog.vehicleModels.count) xe add-on · \(looseOverrideCount) tệp thay thế"
                cell.detailTextLabel?.text = hasIssues ? "\(status)\n\(dlcCatalog.problems.first ?? "")" : "\(status)\(engineRunning ? " · Khởi động lại game để áp dụng" : "")"
                cell.imageView?.image = UIImage(systemName: hasIssues ? "exclamationmark.triangle.fill" : "checkmark.shield.fill")
                cell.imageView?.tintColor = hasIssues ? Theme.warning : Theme.ok
                cell.accessoryType = hasIssues ? .disclosureIndicator : .none
                return cell
            }
            if indexPath.row == 4 {
                let rs = ReShadeSettings.current
                cell.textLabel?.text = L10n.text("ReShade PC (.ini & Bộ lọc màu)")
                cell.detailTextLabel?.text = rs.activeININame.map { "Đang dùng: \($0)" } ?? rs.preset.title
                cell.imageView?.image = UIImage(systemName: "camera.filters")
                cell.imageView?.tintColor = Theme.neonPurple
                cell.accessoryType = .disclosureIndicator
                return cell
            }
            if indexPath.row == 5 {
                let st = PGMapGetStatus()
                cell.textLabel?.text = L10n.text("Map Editor & Mod Map (.xml)")
                if st.activeEntities > 0 {
                    cell.detailTextLabel?.text = "Đang nạp '\(MapXMLStore.activeMapName ?? "Map")': \(st.activeEntities) vật thể"
                } else if let auto = MapXMLStore.autoLoadRelativePath {
                    cell.detailTextLabel?.text = "Tự nạp: \((auto as NSString).lastPathComponent)"
                } else {
                    cell.detailTextLabel?.text = L10n.text("Nạp/Gỡ Map Editor & Menyoo .xml · Không cần ScriptHookV")
                }
                cell.imageView?.image = UIImage(systemName: "map.fill")
                cell.imageView?.tintColor = Theme.ok
                cell.accessoryType = .disclosureIndicator
                return cell
            }
            let titles = [
                L10n.text("Nhập Mod từ tệp (.zip, .7z, .rar, .oiv, .rpf, .meta)"),
                L10n.text("Vị trí thư mục Mod"),
                L10n.text("Làm mới danh sách Mod")
            ]
            let subs = [
                L10n.text("Chọn tệp từ Tệp hoặc iCloud để tự động cài vào SUBIN V"),
                "Files › On My iPhone › SUBIN V › mods",
                L10n.text("Quét lại thư mục sau khi chép file qua máy tính hoặc app Tệp")
            ]
            let icons = ["square.and.arrow.down.fill", "folder.fill.badge.gearshape", "arrow.clockwise"]
            cell.textLabel?.text = titles[indexPath.row]
            cell.detailTextLabel?.text = subs[indexPath.row]
            cell.imageView?.image = UIImage(systemName: icons[indexPath.row])
            cell.imageView?.tintColor = Theme.accent
            cell.accessoryType = indexPath.row == 0 ? .disclosureIndicator : .none

        case 1:
            if modFiles.isEmpty {
                cell.textLabel?.text = L10n.text("Chưa có tệp Mod nào")
                cell.detailTextLabel?.text = L10n.text("Bấm 'Nhập Mod từ tệp' ở trên hoặc chép file vào thư mục SUBIN V/mods.")
                cell.imageView?.image = UIImage(systemName: "tray")
                cell.imageView?.tintColor = Theme.secondaryText
                cell.selectionStyle = .none
            } else {
                let mod = modFiles[indexPath.row]
                cell.textLabel?.text = mod.name
                let sizeStr = ByteCountFormatter.string(fromByteCount: mod.size, countStyle: .file)
                let dateStr = DateFormatter.localizedString(from: mod.modified, dateStyle: .short, timeStyle: .short)
                cell.detailTextLabel?.text = "\(sizeStr) · \(dateStr) · \(mod.isEnabled ? L10n.text("Đang bật") : L10n.text("Đã tắt"))"
                cell.imageView?.image = UIImage(systemName: mod.isEnabled ? "checkmark.circle.fill" : "xmark.circle")
                cell.imageView?.tintColor = mod.isEnabled ? Theme.accent : .systemGray
                cell.accessoryType = .detailButton
            }

        case 2:
            if indexPath.row == 0 {
                cell.textLabel?.text = L10n.text("Gọi xe theo tên Model (Custom Spawn…)")
                cell.detailTextLabel?.text = L10n.text("Nhập tên model bất kỳ (ví dụ: mbslk, sultan, buzzard…)")
                cell.imageView?.image = UIImage(systemName: "magnifyingglass.circle.fill")
                cell.imageView?.tintColor = Theme.accent
                cell.accessoryType = .disclosureIndicator
            } else if indexPath.row <= dlcCatalog.vehicleModels.count {
                let model = dlcCatalog.vehicleModels[indexPath.row - 1]
                cell.textLabel?.text = "Xe Mod: \(model.uppercased())"
                cell.detailTextLabel?.text = L10n.text("Phương tiện từ gói DLC Add-on đã cài. Bấm để triệu hồi ngay.")
                cell.imageView?.image = UIImage(systemName: "star.fill")
                cell.imageView?.tintColor = .systemYellow
                cell.accessoryType = .disclosureIndicator
            } else {
                let index = indexPath.row - 1 - dlcCatalog.vehicleModels.count
                if index < defaultVehicles.count {
                    let v = defaultVehicles[index]
                    cell.textLabel?.text = v.name
                    cell.detailTextLabel?.text = "Model: \(v.model) · " + L10n.text("Bấm để triệu hồi")
                    cell.imageView?.image = UIImage(systemName: v.icon)
                    cell.imageView?.tintColor = Theme.accent
                    cell.accessoryType = .disclosureIndicator
                }
            }

        case 3:
            if indexPath.row == 0 {
                cell.textLabel?.text = L10n.text("Đổi Skin theo tên Model (Custom Ped…)")
                cell.detailTextLabel?.text = L10n.text("Nhập tên model ped add-on hoặc gốc (vd: player_zero, s_m_y_cop_01…)")
                cell.imageView?.image = UIImage(systemName: "person.crop.circle.badge.plus")
                cell.imageView?.tintColor = Theme.accent
                cell.accessoryType = .disclosureIndicator
            } else if indexPath.row <= dlcCatalog.pedModels.count {
                let model = dlcCatalog.pedModels[indexPath.row - 1]
                cell.textLabel?.text = "Skin Mod: \(model.uppercased())"
                cell.detailTextLabel?.text = L10n.text("Skin Ped từ gói DLC Add-on (peds.meta). Bấm để đổi ngay.")
                cell.imageView?.image = UIImage(systemName: "person.fill.checkmark")
                cell.imageView?.tintColor = .systemYellow
                cell.accessoryType = .disclosureIndicator
            }

        case 4:
            if storeMods.isEmpty {
                cell.textLabel?.text = storeLoading ? "Đang tải danh sách Mod Store…" : "Bấm để tải danh sách MLO"
                cell.detailTextLabel?.text = "GitHub Releases · cần Wi‑Fi hoặc 4G"
                cell.imageView?.image = UIImage(systemName: "cloud.and.arrow.down")
                cell.imageView?.tintColor = Theme.accent
            } else if indexPath.row < storeMods.count {
                let mod = storeMods[indexPath.row]
                cell.textLabel?.text = mod.name
                cell.detailTextLabel?.text = "\(mod.version) · \(mod.type.uppercased()) · Legacy · Bấm để tải"
                cell.imageView?.image = UIImage(systemName: "building.2.fill")
                cell.imageView?.tintColor = Theme.ok
                cell.accessoryType = .disclosureIndicator
            }
        default: break
        }
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        case 0:
            if indexPath.row == 0 { pickModFile() }
            else if indexPath.row == 1 { showFolderInfo() }
            else if indexPath.row == 2 { scanMods() }
            else if indexPath.row == 3, !dlcCatalog.problems.isEmpty {
                showAlert(L10n.text("Chi tiết cảnh báo Mod"), dlcCatalog.problems.joined(separator: "\n\n"))
            } else if indexPath.row == 4 {
                let vc = ReShadeViewController()
                vc.onChanged = { [weak self] in self?.tableView.reloadRows(at: [IndexPath(row: 4, section: 0)], with: .none) }
                if let nav = navigationController {
                    nav.pushViewController(vc, animated: true)
                } else {
                    present(UINavigationController(rootViewController: vc), animated: true)
                }
            } else if indexPath.row == 5 {
                let vc = MapEditorViewController(engineRunning: engineRunning)
                if let nav = navigationController {
                    nav.pushViewController(vc, animated: true)
                } else {
                    present(UINavigationController(rootViewController: vc), animated: true)
                }
            }

        case 1:
            guard !modFiles.isEmpty, indexPath.row < modFiles.count else { return }
            toggleMod(at: indexPath.row)

        case 2:
            if indexPath.row == 0 {
                promptCustomVehicleSpawn()
            } else if indexPath.row <= dlcCatalog.vehicleModels.count {
                let model = dlcCatalog.vehicleModels[indexPath.row - 1]
                spawnVehicle(named: model)
            } else {
                let index = indexPath.row - 1 - dlcCatalog.vehicleModels.count
                if index < defaultVehicles.count {
                    spawnVehicle(named: defaultVehicles[index].model)
                }
            }

        case 3:
            if indexPath.row == 0 {
                promptCustomPedSkin()
            } else if indexPath.row <= dlcCatalog.pedModels.count {
                let model = dlcCatalog.pedModels[indexPath.row - 1]
                setPlayerSkin(named: model)
            }

        case 4:
            guard !storeMods.isEmpty, indexPath.row < storeMods.count else {
                storeLoading = true
                tableView.reloadSections(IndexSet(integer: 4), with: .none)
                ModStore.loadCatalog { [weak self] result in
                    guard let self else { return }
                    self.storeLoading = false
                    switch result {
                    case .success(let catalog): self.storeMods = catalog.mods
                    case .failure(let error): self.showAlert("Mod Store", error.localizedDescription)
                    }
                    self.tableView.reloadSections(IndexSet(integer: 4), with: .automatic)
                }
                return
            }
            let mod = storeMods[indexPath.row]
            let alert = UIAlertController(title: mod.name, message: "\(mod.description)\n\nDung lượng: \(ByteCountFormatter.string(fromByteCount: mod.size, countStyle: .file))", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Tải Mod", style: .default) { [weak self] _ in
                guard let self else { return }
                ModStore.install(mod, into: Self.modsDirectory, progress: { _ in }) { result in
                    switch result {
                    case .success: self.showAlert("Mod Store", "Đã cài \(mod.name). Hãy khởi động lại game để áp dụng."); self.scanMods()
                    case .failure(let error): self.showAlert("Mod Store", error.localizedDescription)
                    }
                }
            })
            alert.addAction(UIAlertAction(title: "Hủy", style: .cancel))
            present(alert, animated: true)

        default: break
        }
    }


    private func pickModFile() {
        let types = ModFiles.importExtensions.sorted().map {
            UTType(filenameExtension: $0) ?? UTType(importedAs: "vn.iosvn.mugoat.mod.\($0)", conformingTo: .data)
        }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.delegate = self
        picker.allowsMultipleSelection = true
        present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        let destDir = Self.modsDirectory
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.color = Theme.accent
        spinner.startAnimating()
        navigationItem.leftBarButtonItem = UIBarButtonItem(customView: spinner)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let fm = FileManager.default
            var extractedCount = 0
            var copiedCount = 0
            var rejected: [String] = []

            for url in urls {
                let ext = url.pathExtension.lowercased()
                guard ModFiles.importExtensions.contains(ext),
                      (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else {
                    rejected.append(url.lastPathComponent)
                    continue
                }
                if ext == "7z" {
                    rejected.append("\(url.lastPathComponent): Định dạng .7z chưa được hỗ trợ giải nén trên iOS, hãy đổi sang .zip hoặc .rar")
                } else if ext == "oiv" {
                    do {
                        let report = try OIVInstaller.install(archiveURL: url, into: destDir)
                        extractedCount += report.totalInstalled
                        if !report.warnings.isEmpty {
                            rejected.append(contentsOf: report.warnings)
                        }
                        if report.totalInstalled == 0 && report.warnings.isEmpty {
                            rejected.append("\(url.lastPathComponent): Gói .oiv không có tệp tương thích (DLC .rpf, .meta, .xml, .ini)")
                        }
                    } catch {
                        rejected.append("\(url.lastPathComponent): \(error.localizedDescription)")
                    }
                } else if ModFiles.archiveExtensions.contains(ext) {
                    let count = gi_extract_archive(url.path, destDir.path)
                    if count > 0 {
                        extractedCount += Int(count)
                    } else {
                        rejected.append(url.lastPathComponent)
                    }
                } else if ext == "rpf" {
                    do {
                        _ = try ModRuntime.importPack(url, into: destDir)
                        copiedCount += 1
                    } catch {
                        let target = destDir.appendingPathComponent(url.lastPathComponent)
                        try? fm.removeItem(at: target)
                        if (try? fm.copyItem(at: url, to: target)) != nil {
                            copiedCount += 1
                        } else {
                            rejected.append("\(url.lastPathComponent): \(error.localizedDescription)")
                        }
                    }
                } else if ext == "xml", MapXMLStore.isSupportedMapXML(at: url) {
                    let target = MapXMLStore.mapsDirectory.appendingPathComponent(url.lastPathComponent)
                    try? fm.removeItem(at: target)
                    if (try? fm.copyItem(at: url, to: target)) != nil {
                        copiedCount += 1
                    } else {
                        rejected.append(url.lastPathComponent)
                    }
                } else {
                    let target = destDir.appendingPathComponent(url.lastPathComponent)
                    try? fm.removeItem(at: target)
                    if (try? fm.copyItem(at: url, to: target)) != nil {
                        copiedCount += 1
                    } else {
                        rejected.append(url.lastPathComponent)
                    }
                }
            }

            var messages: [String] = []
            if extractedCount > 0 {
                messages.append(String(format: L10n.text("Đã giải nén %d tệp vào thư mục mods. Tệp hướng dẫn không được tính là mod."), extractedCount))
            }
            if copiedCount > 0 {
                messages.append(String(format: L10n.text("Đã thêm %d tệp mod."), copiedCount))
            }
            if !rejected.isEmpty {
                messages.append(L10n.text("Không thể nhập các tệp sau (định dạng không hỗ trợ hoặc không đọc/giải nén được):") + "\n" + rejected.joined(separator: "\n"))
            }

            DispatchQueue.main.async {
                guard let self else { return }
                self.navigationItem.leftBarButtonItem = nil
                self.scanMods()
                guard !messages.isEmpty else { return }
                self.showAlert(L10n.text("Kết quả nhập Mod"), messages.joined(separator: "\n\n"))
            }
        }
    }

    private func toggleMod(at index: Int) {
        let mod = modFiles[index]
        let sheet = UIAlertController(title: mod.name, message: L10n.text("Chọn thao tác cho bản mod này:"), preferredStyle: .actionSheet)
        let toggleTitle = mod.isEnabled ? L10n.text("Tắt Mod này (.disabled)") : L10n.text("Bật lại Mod này")
        sheet.addAction(UIAlertAction(title: toggleTitle, style: .default) { [weak self] _ in
            guard let self else { return }
            let newURL: URL
            if mod.isEnabled {
                newURL = mod.url.appendingPathExtension("disabled")
            } else {
                newURL = mod.url.deletingPathExtension()
            }
            try? self.fileManager.moveItem(at: mod.url, to: newURL)
            self.scanMods()
        })
        sheet.addAction(UIAlertAction(title: L10n.text("Xóa vĩnh viễn"), style: .destructive) { [weak self] _ in
            guard let self else { return }
            try? self.fileManager.removeItem(at: mod.url)
            self.scanMods()
        })
        sheet.addAction(UIAlertAction(title: L10n.text("Đóng"), style: .cancel))
        if let cell = tableView.cellForRow(at: IndexPath(row: index, section: 1)) {
            sheet.popoverPresentationController?.sourceView = cell
        }
        present(sheet, animated: true)
    }

    private func showFolderInfo() {
        let path = Self.modsDirectory.path
        let alert = UIAlertController(
            title: L10n.text("Thư mục Mod SUBIN V"),
            message: "\(L10n.text("Đường dẫn trên iPhone:"))\n\(path)\n\n\(L10n.text("Mở app 'Tệp' › 'Trên iPhone' › 'SUBIN V' › 'mods' để quản lý hoặc chép đè tệp mod."))",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: L10n.text("Sao chép đường dẫn"), style: .default) { _ in
            UIPasteboard.general.string = path
        })
        alert.addAction(UIAlertAction(title: L10n.text("Đã hiểu"), style: .cancel))
        present(alert, animated: true)
    }

    // MARK: - Vehicle Spawner

    private func spawnVehicle(named model: String) {
        guard engineRunning else {
            showAlert(L10n.text("Chưa vào game"), L10n.text("Vui lòng khởi động và vào game trước khi gọi phương tiện."))
            return
        }
        guard !MugoatOnlineEnabled() else {
            showAlert(L10n.text("Không khả dụng"), L10n.text("Không thể triệu hồi xe trong Online."))
            return
        }
        if let spawnHandler {
            let name = model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !name.isEmpty else { return }
            dismiss(animated: true) { spawnHandler(name) }
            return
        }
        var cleanModel = model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if cleanModel == "mbs1k" { cleanModel = "mbslk" }
        guard !cleanModel.isEmpty else { return }
        let started = cleanModel.withCString { PGSpawnVehicle($0) }
        if started {
            showAlert(L10n.text("Đã gọi xe"), String(format: L10n.text("Đang nạp model '%@'. Xe sẽ xuất hiện ngay trước mặt nhân vật!"), cleanModel))
        } else {
            showAlert(L10n.text("Hệ thống bận"), L10n.text("Đang trong quá trình triệu hồi phương tiện khác. Vui lòng thử lại sau giây lát."))
        }
    }

    private func promptCustomVehicleSpawn() {
        let alert = UIAlertController(
            title: L10n.text("Gọi xe theo tên Model"),
            message: L10n.text("Nhập tên model xe từ bản mod (ví dụ: mbslk) hoặc GTA V gốc (ví dụ: sultan, adder, buzzard):"),
            preferredStyle: .alert
        )
        alert.addTextField { tf in
            tf.placeholder = "mbslk, sultan, buzzard..."
            tf.autocapitalizationType = .none
            tf.autocorrectionType = .no
        }
        alert.addAction(UIAlertAction(title: L10n.text("Gọi xe ngay"), style: .default) { [weak self, weak alert] _ in
            guard let text = alert?.textFields?.first?.text else { return }
            self?.spawnVehicle(named: text)
        })
        alert.addAction(UIAlertAction(title: L10n.text("Hủy"), style: .cancel))
        present(alert, animated: true)
    }

    private func setPlayerSkin(named model: String) {
        guard engineRunning else {
            showAlert(L10n.text("Chưa vào game"), L10n.text("Vui lòng khởi động và vào game trước khi đổi skin nhân vật."))
            return
        }
        guard !MugoatOnlineEnabled() else {
            showAlert(L10n.text("Không khả dụng"), L10n.text("Không thể đổi skin trong Online."))
            return
        }
        let cleanModel = model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleanModel.isEmpty else { return }
        let started = cleanModel.withCString { PGSetPlayerSkin($0) }
        if started {
            showAlert(L10n.text("Đã đổi Skin Ped"), String(format: L10n.text("Đang nạp skin '%@'. Nhân vật sẽ biến đổi ngay!"), cleanModel))
        } else {
            showAlert(L10n.text("Hệ thống bận"), L10n.text("Đang trong quá trình đổi skin khác. Vui lòng thử lại sau giây lát."))
        }
    }

    private func promptCustomPedSkin() {
        let alert = UIAlertController(
            title: L10n.text("Đổi Skin Ped theo tên Model"),
            message: L10n.text("Nhập tên model ped add-on từ peds.meta hoặc GTA V gốc (ví dụ: player_zero, s_m_y_cop_01):"),
            preferredStyle: .alert
        )
        alert.addTextField { tf in
            tf.placeholder = "player_zero, s_m_y_cop_01..."
            tf.autocapitalizationType = .none
            tf.autocorrectionType = .no
        }
        alert.addAction(UIAlertAction(title: L10n.text("Đổi Skin ngay"), style: .default) { [weak self, weak alert] _ in
            guard let text = alert?.textFields?.first?.text else { return }
            self?.setPlayerSkin(named: text)
        })
        alert.addAction(UIAlertAction(title: L10n.text("Hủy"), style: .cancel))
        present(alert, animated: true)
    }

    private func showAlert(_ title: String, _ message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L10n.text("Đã hiểu"), style: .default))
        present(alert, animated: true)
    }
}
