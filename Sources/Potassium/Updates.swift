import AppKit
import Observation

/// Asks GitHub for the latest release. Only tells you; it never installs anything itself.
@MainActor @Observable final class Updates {
    static let shared = Updates()
    static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
    static let page = URL(string: "https://github.com/vqol/potassium/releases/latest")!
    static let command = "curl -fsSL https://raw.githubusercontent.com/vqol/potassium/main/install.sh | bash"
    private(set) var newer: String?
    private(set) var checking = false
    private(set) var line = ""
    @ObservationIgnored private var timer: Timer?

    func start() {
        timer?.invalidate()
        timer = nil
        guard Store.shared.prefs.updates, Home.testing == nil else { return }
        let since = Date().timeIntervalSince1970 - Home.defaults.double(forKey: "checkedAt")
        if since > 86400 { check(quietly: true) }
        timer = Timer.scheduledTimer(withTimeInterval: 86400, repeats: true) { _ in MainActor.assumeIsolated { Updates.shared.check(quietly: true) } }
        timer?.tolerance = 3600
    }

    func check(quietly: Bool = false) {
        guard !checking else { return }
        checking = true
        Task {
            defer { checking = false }
            var r = URLRequest(url: URL(string: "https://api.github.com/repos/vqol/potassium/releases/latest")!, timeoutInterval: 15)
            r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            guard let (data, reply) = try? await URLSession(configuration: .ephemeral).data(for: r) else { line = quietly ? "" : "couldn’t reach github. try again later."; return }
            let code = (reply as? HTTPURLResponse)?.statusCode ?? 0
            if code == 200 || code == 404 { Home.defaults.set(Date().timeIntervalSince1970, forKey: "checkedAt") }
            guard code == 200, let tag = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["tag_name"] as? String else {
                line = quietly ? "" : code == 404 ? "no releases yet." : "github said no (\(code)). try again later."
                return
            }
            let latest = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
            if latest.compare(Self.version, options: .numeric) == .orderedDescending {
                if newer != latest, quietly { HUD.show("potassium \(latest) is out") }
                newer = latest
                line = "version \(latest) is out."
            } else {
                newer = nil
                line = "you’re up to date."
            }
        }
    }
}
