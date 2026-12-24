import SwiftUI
import WebKit

/// A small browser inside the launcher. It forgets everything when it closes: no cookies, no history.
@MainActor @Observable final class MiniWeb: NSObject, WKNavigationDelegate, WKUIDelegate {
    static let shared = MiniWeb()
    private(set) var title = ""
    private(set) var loading = false
    private(set) var problem: String?
    @ObservationIgnored private var web: WKWebView?
    @ObservationIgnored private var watching: [NSKeyValueObservation] = []

    var url: URL? { web?.url }

    func view() -> WKWebView {
        if let web { return web }
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent()
        c.mediaTypesRequiringUserActionForPlayback = .all
        let w = WKWebView(frame: .zero, configuration: c)
        w.navigationDelegate = self
        w.uiDelegate = self
        w.allowsBackForwardNavigationGestures = true
        watching = [
            w.observe(\.title) { [weak self] w, _ in MainActor.assumeIsolated { self?.title = w.title ?? "" } },
            w.observe(\.isLoading) { [weak self] w, _ in MainActor.assumeIsolated { self?.loading = w.isLoading } },
        ]
        web = w
        return w
    }

    func open(_ u: URL) { problem = nil; title = u.host() ?? ""; view().load(URLRequest(url: u, timeoutInterval: 30)) }
    func reload() { problem = nil; if let u = web?.url { web?.load(URLRequest(url: u)) } }
    func back() { problem = nil; web?.goBack() }
    func forward() { problem = nil; web?.goForward() }
    func outside() { if let u = web?.url, ["http", "https"].contains(u.scheme) { NSWorkspace.outside?.open(u) } }

    func close() {
        watching = []
        web?.stopLoading()
        web?.removeFromSuperview()
        web = nil
        title = ""; problem = nil; loading = false
    }

    /// Web pages only. A page can't use this to open other apps.
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy {
        let s = a.request.url?.scheme?.lowercased() ?? ""
        if a.shouldPerformDownload { problem = "downloads open in your browser. press ⌘↩."; return .cancel }
        return ["http", "https", "about"].contains(s) || (a.targetFrame?.isMainFrame == false && ["data", "blob"].contains(s)) ? .allow : .cancel
    }
    func webView(_ w: WKWebView, decidePolicyFor r: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if r.canShowMIMEType { return .allow }
        problem = "that’s a file, not a page. press ⌘↩ to get it in your browser."
        return .cancel
    }
    /// Links that want a new window use this one.
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if a.navigationType == .linkActivated { w.load(a.request) }
        return nil
    }
    func webView(_ w: WKWebView, didStartProvisionalNavigation n: WKNavigation!) { problem = nil }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { failed(e) }
    func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { failed(e) }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { problem = "the page stopped. press ⌘R to try again." }
    private func failed(_ e: Error) {
        let e = e as NSError
        // stopped on purpose, or handed to one of the messages above
        if e.code == NSURLErrorCancelled || e.code == 102 { return }
        problem = e.code == NSURLErrorTimedOut ? "that took too long. press ⌘R to try again." : e.localizedDescription.lowercased()
    }
}

struct MiniWebView: View {
    let m: Metrics
    private var web: MiniWeb { .shared }
    var body: some View {
        ZStack {
            Page()
            if web.loading, web.problem == nil, web.title.isEmpty || web.url == nil {
                Color(hex: 0x141417)
                BoneLines(widths: [0.5, 0.9, 0.85, 0.94, 0.7, 0.88, 0.4], height: 13, gap: 15).padding(28 * m.s).frame(maxHeight: .infinity, alignment: .top)
            }
            if let p = web.problem { Color(hex: 0x141417); Text(p).font(.system(size: m.font, weight: .medium)).foregroundStyle(Theme.dim).multilineTextAlignment(.center).padding(40) }
        }
        .clipShape(.rect(cornerRadius: 12 * m.s, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12 * m.s, style: .continuous).strokeBorder(Theme.over(0.1)))
        .padding(.horizontal, 10 * m.s).padding(.bottom, 52 * m.s)
    }

    private struct Page: NSViewRepresentable {
        func makeNSView(context: Context) -> WKWebView { MiniWeb.shared.view() }
        func updateNSView(_ v: WKWebView, context: Context) {}
    }
}
