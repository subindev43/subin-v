import UIKit
import UniformTypeIdentifiers

/// Live Metal ReShade configurator: built-in PC-inspired color/bloom/sharpen presets,
/// `.ini` ReShade preset importer/loader from `SUBIN V/mods`, and real-time sliders.
final class ReShadeViewController: UITableViewController, UIDocumentPickerDelegate {
    private var config = ReShadeSettings.current
    private var iniPresets: [(name: String, url: URL)] = []
    var onChanged: (() -> Void)?

    private struct SliderSpec {
        let title: String
        let min: Float
        let max: Float
        let neutral: Float
        let get: (ReShadeConfig) -> Float
        let set: (inout ReShadeConfig, Float) -> Void
    }

    private let sliders: [SliderSpec] = [
        SliderSpec(title: L10n.text("Phơi sáng (Exposure)"), min: -0.8, max: 0.8, neutral: 0.0, get: { $0.exposure }, set: { $0.exposure = $1 }),
        SliderSpec(title: L10n.text("Tương phản (Contrast)"), min: 0.7, max: 1.5, neutral: 1.0, get: { $0.contrast }, set: { $0.contrast = $1 }),
        SliderSpec(title: L10n.text("Độ bão hòa (Saturation)"), min: 0.4, max: 1.7, neutral: 1.0, get: { $0.saturation }, set: { $0.saturation = $1 }),
        SliderSpec(title: L10n.text("Rung màu (Vibrance)"), min: -0.3, max: 1.0, neutral: 0.0, get: { $0.vibrance }, set: { $0.vibrance = $1 }),
        SliderSpec(title: L10n.text("Đường cong S-Curve"), min: 0.0, max: 1.0, neutral: 0.0, get: { $0.curves }, set: { $0.curves = $1 }),
        SliderSpec(title: L10n.text("Bloom / Ánh sáng đèn"), min: 0.0, max: 1.0, neutral: 0.0, get: { $0.bloom }, set: { $0.bloom = $1 }),
        SliderSpec(title: L10n.text("Độ nét (LumaSharpen)"), min: 0.0, max: 1.4, neutral: 0.0, get: { $0.sharpen }, set: { $0.sharpen = $1 }),
        SliderSpec(title: L10n.text("Tông phim ACES (Filmic)"), min: 0.0, max: 1.0, neutral: 0.0, get: { $0.filmic }, set: { $0.filmic = $1 }),
        SliderSpec(title: L10n.text("Nhiệt màu Ấm / Lạnh"), min: -0.6, max: 0.6, neutral: 0.0, get: { $0.warmth }, set: { $0.warmth = $1 }),
        SliderSpec(title: L10n.text("Tối góc (Vignette)"), min: 0.0, max: 1.0, neutral: 0.0, get: { $0.vignette }, set: { $0.vignette = $1 }),
    ]

    init() {
        super.init(style: .insetGrouped)
        title = L10n.text("ReShade PC (Metal)")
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
        reloadPresets()
    }

    private func reloadPresets() {
        iniPresets = ReShadeSettings.installedINIPresets(in: ModManagerViewController.modsDirectory)
        tableView.reloadData()
    }

    private func commit(_ next: ReShadeConfig) {
        config = next
        ReShadeSettings.current = next
        onChanged?()
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 3 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: return ReShadeBuiltIn.selectablePresets.count
        case 1: return 1 + iniPresets.count
        case 2: return sliders.count
        default: return 0
        }
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0: return L10n.text("Preset ReShade có sẵn")
        case 1: return L10n.text("Preset .ini từ PC (thư mục mods/)")
        case 2: return L10n.text("Tinh chỉnh thông số trực tiếp")
        default: return nil
        }
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch section {
        case 0: return L10n.text("Chạy trực tiếp bằng 1-pass Metal shader (không tốn thêm VRAM), có hiệu lực ngay cả khi đang ở trong game.")
        case 1: return L10n.text("Chép tệp .ini của ReShade PC (NVE, QuantV, GTA5_Preset.ini…) vào Tệp › Trên iPhone › SUBIN V › mods hoặc bấm Nhập tệp .ini.")
        default: return nil
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "rsCell") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "rsCell")
        cell.accessoryView = nil
        cell.accessoryType = .none
        cell.selectionStyle = .default
        cell.backgroundColor = Theme.rowBackground
        cell.textLabel?.textColor = Theme.text
        cell.detailTextLabel?.textColor = Theme.secondaryText
        cell.detailTextLabel?.numberOfLines = 2
        cell.imageView?.image = nil

        switch indexPath.section {
        case 0:
            let item = ReShadeBuiltIn.selectablePresets[indexPath.row]
            cell.textLabel?.text = item.title
            cell.detailTextLabel?.text = item.subtitle
            cell.accessoryType = (config.preset == item && config.activeININame == nil) ? .checkmark : .none
        case 1:
            if indexPath.row == 0 {
                cell.textLabel?.text = L10n.text("Nhập tệp .ini ReShade PC…")
                cell.detailTextLabel?.text = L10n.text("Chọn file .ini từ app Tệp hoặc iCloud để áp dụng ngay")
                cell.imageView?.image = UIImage(systemName: "doc.badge.plus")
                cell.imageView?.tintColor = Theme.accent
                cell.accessoryType = .disclosureIndicator
            } else {
                let ini = iniPresets[indexPath.row - 1]
                cell.textLabel?.text = ini.name + ".ini"
                cell.detailTextLabel?.text = L10n.text("Bấm để nạp cấu hình ReShade từ file .ini này")
                cell.imageView?.image = UIImage(systemName: "slider.horizontal.3")
                cell.imageView?.tintColor = Theme.neonPurple
                let selected = (config.preset == .custom && config.activeININame == ini.url.lastPathComponent)
                cell.accessoryType = selected ? .checkmark : .none
            }
        case 2:
            let spec = sliders[indexPath.row]
            let val = spec.get(config)
            cell.selectionStyle = .none
            cell.textLabel?.text = "\(spec.title): \(String(format: "%.2f", val))"
            cell.detailTextLabel?.text = nil
            let control = UISlider(frame: CGRect(x: 0, y: 0, width: 150, height: 32))
            control.minimumValue = spec.min
            control.maximumValue = spec.max
            control.value = val
            control.tintColor = Theme.accent
            control.addAction(UIAction { [weak self, weak cell] action in
                guard let self, let slider = action.sender as? UISlider else { return }
                var next = self.config
                if next.preset == .off {
                    next = ReShadeConfig.builtIn(.custom)
                    next.exposure = 0; next.contrast = 1; next.saturation = 1
                    next.vibrance = 0; next.curves = 0; next.bloom = 0
                    next.sharpen = 0; next.vignette = 0; next.warmth = 0; next.filmic = 0
                } else {
                    next.preset = .custom
                }
                spec.set(&next, slider.value)
                self.commit(next)
                cell?.textLabel?.text = "\(spec.title): \(String(format: "%.2f", slider.value))"
            }, for: .valueChanged)
            cell.accessoryView = control
        default:
            break
        }
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 0 {
            let chosen = ReShadeBuiltIn.selectablePresets[indexPath.row]
            commit(ReShadeConfig.builtIn(chosen))
            tableView.reloadData()
        } else if indexPath.section == 1 {
            if indexPath.row == 0 {
                let iniType = UTType(filenameExtension: "ini") ?? UTType(importedAs: "vn.iosvn.mugoat.mod.ini", conformingTo: .plainText)
                let picker = UIDocumentPickerViewController(forOpeningContentTypes: [iniType], asCopy: true)
                picker.delegate = self
                present(picker, animated: true)
            } else {
                let ini = iniPresets[indexPath.row - 1]
                if let parsed = ReShadeINIParser.parse(url: ini.url, name: ini.url.lastPathComponent) {
                    commit(parsed)
                    tableView.reloadData()
                } else {
                    let alert = UIAlertController(
                        title: L10n.text("Không đọc được .ini"),
                        message: L10n.text("Tệp không có thông số ReShade hợp lệ (Vibrance, Curves, Sharpen, Bloom, Tonemap…)."),
                        preferredStyle: .alert
                    )
                    alert.addAction(UIAlertAction(title: "OK", style: .default))
                    present(alert, animated: true)
                }
            }
        }
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let src = urls.first else { return }
        let dest = ModManagerViewController.modsDirectory.appendingPathComponent(src.lastPathComponent)
        try? FileManager.default.removeItem(at: dest)
        do {
            try FileManager.default.copyItem(at: src, to: dest)
            if let parsed = ReShadeINIParser.parse(url: dest, name: dest.lastPathComponent) {
                commit(parsed)
            }
            reloadPresets()
        } catch {
            let alert = UIAlertController(title: L10n.text("Lỗi nhập .ini"), message: error.localizedDescription, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: true)
        }
    }
}
