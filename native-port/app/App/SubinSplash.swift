import UIKit

// MARK: - Subin V splash screen
// Pink→purple gradient, glowing S logo, banner art, and a loading bar.
// Shown at every app launch; fades into the real root when loading completes.

final class SubinSplashViewController: UIViewController {

    // MARK: assets (drawn in code — no image files required; set images if available)
    private let bannerImage: UIImage? = UIImage(named: "SubinBanner")
    private let logoImage: UIImage? = UIImage(named: "SubinLogo")

    private var progressTimer: Timer?
    private var progress: CGFloat = 0

    private let container = UIView()
    private let logoView = UIImageView()
    private let titleLabel = UILabel()
    private let versionLabel = UILabel()
    private let barTrack = UIView()
    private let barFill = UIView()
    private let barGradient = CAGradientLayer()
    private let statusLabel = UILabel()

    // Steps shown while the real app initialises beneath the splash.
    private static let steps = [
        "Đang khởi động Subin V…",
        "Đang nạp giao diện…",
        "Đang kiểm tra game files…",
        "Sẵn sàng!"
    ]
    private var stepIndex = 0

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = SubinTheme.surface
        overrideUserInterfaceStyle = .dark

        // Banner backdrop (the Vice City art if bundled, else gradient)
        let backdrop = UIView()
        backdrop.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(backdrop)
        if let banner = bannerImage {
            let iv = UIImageView(image: banner)
            iv.contentMode = .scaleAspectFill
            iv.translatesAutoresizingMaskIntoConstraints = false
            backdrop.addSubview(iv)
            NSLayoutConstraint.activate([
                iv.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor),
                iv.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor),
                iv.topAnchor.constraint(equalTo: backdrop.topAnchor),
                iv.bottomAnchor.constraint(equalTo: backdrop.bottomAnchor),
            ])
        } else {
            backdrop.backgroundColor = .clear
            let g = CAGradientLayer()
            g.colors = [SubinTheme.pink.cgColor, SubinTheme.purple.cgColor]
            g.startPoint = CGPoint(x: 0, y: 0)
            g.endPoint = CGPoint(x: 1, y: 1)
            backdrop.layer.addSublayer(g)
            DispatchQueue.main.async {
                g.frame = backdrop.bounds
            }
        }
        // bottom shade so the content below reads well
        let shade = GradientView(colors: [.init(white: 0, alpha: 0),
                                          .init(white: 0, alpha: 0.72)],
                                 locations: [0, 1], horizontal: false)
        shade.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(shade)
        NSLayoutConstraint.activate([
            shade.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor),
            shade.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor),
            shade.topAnchor.constraint(equalTo: backdrop.centerYAnchor),
            shade.bottomAnchor.constraint(equalTo: backdrop.bottomAnchor),
        ])

        // Logo: big rounded S
        logoView.image = logoImage
        logoView.contentMode = .scaleAspectFit
        logoView.translatesAutoresizingMaskIntoConstraints = false
        logoView.layer.cornerRadius = 24
        logoView.layer.masksToBounds = true
        view.addSubview(logoView)

        // Title + version chip
        titleLabel.text = "MENU SUBIN V"
        titleLabel.font = SubinTheme.font(34, .heavy)
        titleLabel.textColor = .white
        titleLabel.textAlignment = .center
        titleLabel.layer.shadowColor = UIColor.black.withAlphaComponent(0.5).cgColor
        titleLabel.layer.shadowOpacity = 1
        titleLabel.layer.shadowRadius = 6
        titleLabel.layer.shadowOffset = .zero
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)

        versionLabel.text = "v1.0"
        versionLabel.font = SubinTheme.font(14, .bold)
        versionLabel.textColor = .white
        versionLabel.backgroundColor = SubinTheme.pink.withAlphaComponent(0.9)
        versionLabel.layer.cornerRadius = 10
        versionLabel.layer.masksToBounds = true
        versionLabel.textAlignment = .center
        versionLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(versionLabel)

        // Loading bar
        barTrack.backgroundColor = UIColor(white: 1, alpha: 0.16)
        barTrack.layer.cornerRadius = 6
        barTrack.clipsToBounds = true
        barTrack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(barTrack)

        barFill.backgroundColor = .white // gradient layer sits above, acting as the visual fill
        barFill.layer.cornerRadius = 6
        barFill.translatesAutoresizingMaskIntoConstraints = false
        barFill.layer.addSublayer(barGradient)
        barGradient.colors = [SubinTheme.pink.cgColor, SubinTheme.purple.cgColor]
        barGradient.startPoint = CGPoint(x: 0, y: 0.5)
        barGradient.endPoint = CGPoint(x: 1, y: 0.5)
        barFill.layer.mask = nil

        view.addSubview(barFill)

        statusLabel.text = Self.steps[0]
        statusLabel.font = SubinTheme.font(13, .semibold)
        statusLabel.textColor = SubinTheme.secondaryText
        statusLabel.textAlignment = .center
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(statusLabel)

        NSLayoutConstraint.activate([
            backdrop.topAnchor.constraint(equalTo: view.topAnchor),
            backdrop.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            backdrop.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            backdrop.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            logoView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            logoView.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -80),
            logoView.widthAnchor.constraint(equalToConstant: 110),
            logoView.heightAnchor.constraint(equalToConstant: 110),

            titleLabel.topAnchor.constraint(equalTo: logoView.bottomAnchor, constant: 18),
            titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -20),
            titleLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),

            versionLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 10),
            versionLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            versionLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 58),
            versionLabel.heightAnchor.constraint(equalToConstant: 26),

            barTrack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 48),
            barTrack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -48),
            barTrack.topAnchor.constraint(equalTo: versionLabel.bottomAnchor, constant: 42),
            barTrack.heightAnchor.constraint(equalToConstant: 12),

            barFill.leadingAnchor.constraint(equalTo: barTrack.leadingAnchor),
            barFill.topAnchor.constraint(equalTo: barTrack.topAnchor),
            barFill.bottomAnchor.constraint(equalTo: barTrack.bottomAnchor),
            barFill.widthAnchor.constraint(equalTo: barTrack.widthAnchor, multiplier: 0),

            statusLabel.topAnchor.constraint(equalTo: barTrack.bottomAnchor, constant: 12),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        barGradient.frame = barFill.bounds
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        startLoading()
    }

    private func startLoading() {
        progressTimer?.invalidate()
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.03, repeats: true) { [weak self] _ in
            guard let self else { return }
            // decelerating fill: fast at first, slows near the end
            self.progress = min(1, self.progress + max(0.004, (1 - self.progress) * 0.035))
            self.barFill.removeConstraint(self.barFill.constraints.first { $0.firstAttribute == .width } ?? NSLayoutConstraint())
            self.barFill.widthAnchor.constraint(equalTo: self.barTrack.widthAnchor, multiplier: self.progress).isActive = true
            let step = min(Self.steps.count - 1, Int(self.progress * CGFloat(Self.steps.count)))
            if step != self.stepIndex {
                self.stepIndex = step
                self.statusLabel.text = Self.steps[step]
            }
            if self.progress >= 1 {
                self.progressTimer?.invalidate()
                self.progressTimer = nil
                self.finish()
            }
        }
        // Breathe the logo slightly while loading.
        UIView.animate(withDuration: 1.2, delay: 0, options: [.repeat, .autoreverse, .curveEaseInOut]) {
            self.logoView.transform = CGAffineTransform(scaleX: 1.05, y: 1.05)
        }
    }

    private func finish() {
        statusLabel.text = Self.steps.last
        UIView.animate(withDuration: 0.35, animations: {
            self.view.alpha = 0
            self.logoView.transform = .identity
        }, completion: { _ in
            self.willMove(toParent: nil)
            self.view.removeFromSuperview()
            self.removeFromParent()
        })
    }

    deinit { progressTimer?.invalidate() }
}

// MARK: - Wire-in

extension AppDelegate {
    /// Replace AppDelegate.didFinishLaunching root with:
    ///
    ///     let window = UIWindow(frame: UIScreen.main.bounds)
    ///     let root = NativePortViewController()
    ///     window.rootViewController = root
    ///     window.makeKeyAndVisible()
    ///     let splash = SubinSplashViewController()
    ///     window.addSubview(splash.view)   // splash overlays the root
    ///     self.window = window
    ///
    /// The splash fills itself with the banner art, animates a gradient loading
    /// bar and fades away once done, revealing the real launcher below.
    static func presentSubinSplash(in window: UIWindow) {
        let splash = SubinSplashViewController()
        splash.view.frame = window.bounds
        splash.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(splash.view)
        window.bringSubviewToFront(splash.view)
    }
}
