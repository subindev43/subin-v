import UIKit

// MARK: - Subin V theme tokens (pink → purple)

enum SubinTheme {
    static let pink = UIColor(red: 255/255, green: 92/255, blue: 170/255, alpha: 1)
    static let purple = UIColor(red: 168/255, green: 85/255, blue: 255/255, alpha: 1)
    static let deepPink = UIColor(red: 232/255, green: 58/255, blue: 160/255, alpha: 1)
    static let text = UIColor.white
    static let secondaryText = UIColor(red: 235/255, green: 225/255, blue: 240/255, alpha: 1)
    static let surface = UIColor(red: 26/255, green: 10/255, blue: 30/255, alpha: 1)   // dark plum
    static let raised = UIColor(red: 42/255, green: 18/255, blue: 48/255, alpha: 1)
    static let stroke = UIColor(red: 120/255, green: 60/255, blue: 130/255, alpha: 1)

    static func font(_ size: CGFloat, _ weight: UIFont.Weight = .semibold) -> UIFont {
        .systemFont(ofSize: size, weight: weight)
    }

    static func gradient(colors: [UIColor], cornerRadius: CGFloat = 16) -> UIView {
        let view = UIView()
        view.layer.cornerRadius = cornerRadius
        view.clipsToBounds = true
        applyGradient(to: view, colors: colors)
        return view
    }

    static func applyGradient(to view: UIView, colors: [UIColor]) {
        let gradient = CAGradientLayer()
        gradient.frame = view.bounds
        gradient.colors = colors.map(\.cgColor)
        gradient.startPoint = CGPoint(x: 0, y: 0)
        gradient.endPoint = CGPoint(x: 1, y: 1)
        gradient.cornerRadius = view.layer.cornerRadius
        // keep layer in sync on rotation/resize
        view.layoutIfNeeded()
        gradient.frame = view.bounds
        view.layer.sublayers?.removeAll { $0 is CAGradientLayer }
        view.layer.insertSublayer(gradient, at: 0)
        // re-fit on next layout pass
        DispatchQueue.main.async {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            gradient.frame = view.bounds
            CATransaction.commit()
        }
    }

    static func button(_ title: String, symbol: String? = nil, filled: Bool = true) -> UIButton {
        var config = UIButton.Configuration.filled()
        config.title = title
        if let symbol {
            config.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(weight: .bold))
            config.imagePadding = 8
        }
        config.cornerStyle = .capsule
        config.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 22, bottom: 12, trailing: 22)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { a in
            var a = a; a.font = SubinTheme.font(16, .bold); return a
        }
        config.background.strokeWidth = filled ? 0 : 1
        config.background.strokeColor = stroke
        let button = UIButton(configuration: config)
        let fg = filled ? UIColor.white : text
        config.baseForegroundColor = fg
        button.configurationUpdateHandler = { button in
            if filled {
                button.configuration?.background.backgroundColor = button.isHighlighted ? deepPink : pink
                button.configuration?.baseForegroundColor = .white
            } else {
                button.configuration?.background.backgroundColor = button.isHighlighted ? raised : surface
                button.configuration?.baseForegroundColor = text
            }
        }
        if filled {
            button.layer.shadowColor = purple.cgColor
            button.layer.shadowOpacity = 0.35
            button.layer.shadowRadius = 10
            button.layer.shadowOffset = .zero
        }
        return button
    }
}

// MARK: - Subin V menu header (logo S + "MENU SUBIN V  v1.0")

final class SubinMenuHeaderView: UIView {
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let bg = GradientView(colors: [SubinTheme.pink, SubinTheme.purple],
                              locations: [0, 1], horizontal: false)
        bg.translatesAutoresizingMaskIntoConstraints = false
        addSubview(bg)

        // Logo: use bundled "SubinLogo" image if present, else draw an S badge.
        let logo = UIImageView(image: UIImage(named: "SubinLogo"))
        logo.contentMode = .scaleAspectFit
        logo.translatesAutoresizingMaskIntoConstraints = false
        logo.layer.cornerRadius = 12
        logo.layer.masksToBounds = true
        if logo.image == nil {
            let badge = UIView()
            badge.translatesAutoresizingMaskIntoConstraints = false
            badge.backgroundColor = .white
            badge.layer.cornerRadius = 12
            let label = UILabel()
            label.text = "S"
            label.font = SubinTheme.font(28, .heavy)
            label.textColor = SubinTheme.purple
            label.translatesAutoresizingMaskIntoConstraints = false
            badge.addSubview(label)
            NSLayoutConstraint.activate([
                label.centerXAnchor.constraint(equalTo: badge.centerXAnchor),
                label.centerYAnchor.constraint(equalTo: badge.centerYAnchor, constant: 1),
            ])
            logo.addSubview(badge)
            NSLayoutConstraint.activate([
                badge.leadingAnchor.constraint(equalTo: logo.leadingAnchor),
                badge.trailingAnchor.constraint(equalTo: logo.trailingAnchor),
                badge.topAnchor.constraint(equalTo: logo.topAnchor),
                badge.bottomAnchor.constraint(equalTo: logo.bottomAnchor),
            ])
        }
        addSubview(logo)

        let title = UILabel()
        title.text = "MENU SUBIN V"
        title.font = SubinTheme.font(22, .heavy)
        title.textColor = .white
        title.translatesAutoresizingMaskIntoConstraints = false

        let version = UILabel()
        version.text = "v1.0"
        version.font = SubinTheme.font(13, .bold)
        version.textColor = UIColor.white.withAlphaComponent(0.9)
        version.backgroundColor = UIColor(white: 1, alpha: 0.22)
        version.layer.cornerRadius = 8
        version.layer.masksToBounds = true
        version.textAlignment = .center
        version.translatesAutoresizingMaskIntoConstraints = false

        addSubview(title)
        addSubview(version)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 64),
            bg.leadingAnchor.constraint(equalTo: leadingAnchor),
            bg.trailingAnchor.constraint(equalTo: trailingAnchor),
            bg.topAnchor.constraint(equalTo: topAnchor),
            bg.bottomAnchor.constraint(equalTo: bottomAnchor),
            logo.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            logo.centerYAnchor.constraint(equalTo: centerYAnchor),
            logo.widthAnchor.constraint(equalToConstant: 44),
            logo.heightAnchor.constraint(equalToConstant: 44),
            title.leadingAnchor.constraint(equalTo: logo.trailingAnchor, constant: 12),
            title.centerYAnchor.constraint(equalTo: centerYAnchor),
            version.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            version.centerYAnchor.constraint(equalTo: centerYAnchor),
            version.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
            version.heightAnchor.constraint(equalToConstant: 24),
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

// MARK: - Subin V in-game menu

/// Pink/purple "MENU SUBIN V v1.0" overlay presented over the running game.
/// Reuses the engine bridges the built-in Mod Manager already calls:
/// cheats -> PGApplyCheatConsole/Gamepad, teleport -> PGTeleportToWaypoint,
/// vehicles -> spawnHandler (wired by NativePortViewController).
final class SubinMenuViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UISearchResultsUpdating {
    enum Tab: Int, CaseIterable {
        case cheats = 0
        case vehicles = 1
        case teleport = 2
        var title: String { ["Cheats", "Xe", "Teleport"][rawValue] }
        var symbol: String { ["bolt.fill", "car.fill", "location.fill"][rawValue] }
    }

    /// Vehicles offered in the Subin menu. Mirrors ModManagerViewController.defaultVehicles
    /// plus the DLC packs already installed under Files › SUBIN V › mods.
    static let defaultVehicles: [(name: String, model: String)] = [
        ("Karin Sultan (4 cửa)", "sultan"),
        ("Trực thăng Buzzard Attack", "buzzard"),
        ("Mô tô bay Oppressor Mk II", "oppressor2"),
        ("Siêu xe Truffade Adder", "adder"),
        ("Mô tô Pegassi Bati 801", "bati")
    ]

    private var dlcVehicleModels: [String] {
        ModRuntime.catalog(ModManagerViewController.modsDirectory).vehicleModels
    }

    private let engineRunning: Bool
    private let spawnHandler: ((String) -> Void)?
    private let teleportHandler: (() -> Void)?
    private let cheatHandler: ((String, CheatInputMode) -> Void)?
    private var cheatsAllowed: Bool
    private var tab: Tab = .cheats
    private var filtered: [CheatItem] { CHEAT_LIST }
    private let table = UITableView(frame: .zero, style: .insetGrouped)
    private let search = UISearchController(searchResultsController: nil)

    init(engineRunning: Bool,
         spawnHandler: ((String) -> Void)?,
         teleportHandler: (() -> Void)?,
         cheatHandler: ((String, CheatInputMode) -> Void)?,
         cheatsAllowed: Bool) {
        self.engineRunning = engineRunning
        self.spawnHandler = spawnHandler
        self.teleportHandler = teleportHandler
        self.cheatHandler = cheatHandler
        self.cheatsAllowed = cheatsAllowed
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = SubinTheme.surface
        overrideUserInterfaceStyle = .dark

        let header = SubinMenuHeaderView()
        view.addSubview(header)

        let tabBar = UISegmentedControl(items: Tab.allCases.map(\.title))
        tabBar.selectedSegmentIndex = 0
        tabBar.selectedSegmentTintColor = SubinTheme.pink
        tabBar.setTitleTextAttributes([.foregroundColor: UIColor.white, .font: SubinTheme.font(14, .bold)], for: .normal)
        tabBar.setTitleTextAttributes([.foregroundColor: UIColor.white, .font: SubinTheme.font(14, .bold)], for: .selected)
        tabBar.addTarget(self, action: #selector(switchTab(_:)), for: .valueChanged)
        tabBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tabBar)

        table.translatesAutoresizingMaskIntoConstraints = false
        table.dataSource = self
        table.delegate = self
        table.backgroundColor = .clear
        table.separatorColor = SubinTheme.stroke.withAlphaComponent(0.4)
        view.addSubview(table)

        search.searchResultsUpdater = self
        search.obscuresBackgroundDuringPresentation = false
        search.searchBar.placeholder = "Tìm cheat hoặc xe…"
        search.searchBar.barTintColor = SubinTheme.surface
        definesPresentationContext = true

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.topAnchor),
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tabBar.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 10),
            tabBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            tabBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            table.topAnchor.constraint(equalTo: tabBar.bottomAnchor, constant: 8),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            image: UIImage(systemName: "xmark.circle.fill"),
            primaryAction: UIAction { [weak self] _ in self?.dismiss(animated: true) })
        navigationItem.rightBarButtonItem?.tintColor = SubinTheme.pink
    }

    @objc private func switchTab(_ sender: UISegmentedControl) {
        tab = Tab(rawValue: sender.selectedSegmentIndex) ?? .cheats
        table.reloadData()
    }

    // MARK: search

    func updateSearchResults(for searchController: UISearchController) {
        table.reloadData()
    }

    private var query: String {
        search.searchBar.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    // MARK: table

    func numberOfSections(in tableView: UITableView) -> Int { 1 }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch tab {
        case .cheats:
            let q = query
            guard !q.isEmpty else { return CHEAT_LIST.count }
            return CHEAT_LIST.filter { [$0.name, $0.desc, $0.category, $0.code].contains { $0.localizedCaseInsensitiveContains(q) } }.count
        case .vehicles:
            return Self.defaultVehicles.count + dlcVehicleModels.count
        case .teleport:
            return 3
        }
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch tab {
        case .cheats: return "CHEATS (\(tableView.numberOfRows(inSection: 0)))"
        case .vehicles: return "XE"
        case .teleport: return "DI CHUYỂN"
        }
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: "subin-cell")
        cell.backgroundColor = SubinTheme.raised.withAlphaComponent(0.85)
        cell.layer.cornerRadius = 14
        cell.clipsToBounds = true
        cell.textLabel?.textColor = SubinTheme.text
        cell.textLabel?.font = SubinTheme.font(16, .semibold)
        cell.detailTextLabel?.textColor = SubinTheme.secondaryText
        cell.detailTextLabel?.font = SubinTheme.font(12)
        cell.tintColor = SubinTheme.pink
        let check = UIImageView(image: UIImage(systemName: "chevron.right"))
        check.tintColor = SubinTheme.pink
        cell.accessoryView = check

        switch tab {
        case .cheats:
            let q = query
            let list = q.isEmpty ? CHEAT_LIST : CHEAT_LIST.filter { [$0.name, $0.desc, $0.category, $0.code].contains { $0.localizedCaseInsensitiveContains(q) } }
            let item = list[indexPath.row]
            cell.textLabel?.text = item.name
            cell.detailTextLabel?.text = "\(item.category) · \(item.code)"
        case .vehicles:
            let dlc = dlcVehicleModels
            let vehicles = dlc.map { ($0, $0) } + Self.defaultVehicles.map { ($0.model, $0.name) }
            let (model, name) = vehicles[indexPath.row]
            cell.textLabel?.text = name
            cell.detailTextLabel?.text = model
        case .teleport:
            let rows = [("Đến waypoint trên bản đồ", "location.fill"),
                        ("Sức khỏe đầy", "cross.case.fill"),
                        ("Sửa xe hiện tại", "wrench.fill")]
            cell.textLabel?.text = rows[indexPath.row].0
            cell.detailTextLabel?.text = nil
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch tab {
        case .cheats:
            let q = query
            let list = q.isEmpty ? CHEAT_LIST : CHEAT_LIST.filter { [$0.name, $0.desc, $0.category, $0.code].contains { $0.localizedCaseInsensitiveContains(q) } }
            let item = list[indexPath.row]
            guard cheatsAllowed else { return }
            cheatHandler?(item.code, .console)
        case .vehicles:
            let dlc = dlcVehicleModels
            let models = dlc + Self.defaultVehicles.map(\.model)
            spawnHandler?(models[indexPath.row])
        case .teleport:
            if indexPath.row == 0 { teleportHandler?() }
        }
    }
}

// MARK: - Wire-in helper

extension SubinMenuViewController {
    /// Present the Subin menu from the game screen, mirroring showModManager() wiring.
    @discardableResult
    static func present(from presenter: UIViewController,
                        engineRunning: Bool,
                        spawnHandler: ((String) -> Void)?,
                        teleportHandler: (() -> Void)?,
                        cheatHandler: ((String, CheatInputMode) -> Void)?,
                        cheatsAllowed: Bool) -> SubinMenuViewController {
        let controller = SubinMenuViewController(engineRunning: engineRunning,
                                                 spawnHandler: spawnHandler,
                                                 teleportHandler: teleportHandler,
                                                 cheatHandler: cheatHandler,
                                                 cheatsAllowed: cheatsAllowed)
        let navigation = UINavigationController(rootViewController: controller)
        navigation.overrideUserInterfaceStyle = .dark
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = SubinTheme.surface
        appearance.titleTextAttributes = [.foregroundColor: SubinTheme.text, .font: SubinTheme.font(18, .heavy)]
        navigation.navigationBar.standardAppearance = appearance
        navigation.navigationBar.scrollEdgeAppearance = appearance
        navigation.navigationBar.tintColor = SubinTheme.pink
        presenter.present(navigation, animated: true)
        return controller
    }
}
