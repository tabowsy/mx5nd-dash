import UIKit
import WebKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let ws = scene as? UIWindowScene else { return }
        let w = UIWindow(windowScene: ws)
        w.rootViewController = DashController()
        w.makeKeyAndVisible()
        window = w
    }
}

/// Shows the bundled dashboard page and answers the calls that bridge.js makes.
final class DashController: UIViewController, WKNavigationDelegate, WKScriptMessageHandlerWithReply {
    // The page is served from the bundle under this address, so storage and secure-context features work offline.
    private let page = URL(string: "https://tabowsy.github.io/mx5nd-dash/")!
    private var web: WKWebView!
    private var ble: Bluetooth!
    private var bg: NSKeyValueObservation?

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        let cfg = WKWebViewConfiguration()
        let info = Bundle.main.infoDictionary ?? [:]
        let app = "window.__app = {version: \"\(info["CFBundleShortVersionString"] ?? "")\", build: \"\(info["CFBundleVersion"] ?? "")\"};"
        cfg.userContentController.addUserScript(WKUserScript(source: app, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        cfg.userContentController.addUserScript(WKUserScript(source: text("bridge.js"), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        cfg.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "native")
        web = WKWebView(frame: .zero, configuration: cfg)
        web.navigationDelegate = self
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.bounces = false
        web.isOpaque = false
        web.translatesAutoresizingMaskIntoConstraints = false
        #if DEBUG
        web.isInspectable = true
        #endif
        view.backgroundColor = .black
        view.addSubview(web)
        let s = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            web.topAnchor.constraint(equalTo: s.topAnchor), web.bottomAnchor.constraint(equalTo: s.bottomAnchor),
            web.leadingAnchor.constraint(equalTo: s.leadingAnchor), web.trailingAnchor.constraint(equalTo: s.trailingAnchor)])
        // Fill the area around the notch with the page's own background.
        bg = web.observe(\.underPageBackgroundColor, options: [.new]) { [weak self] w, _ in
            self?.view.backgroundColor = w.underPageBackgroundColor
        }
        ble = Bluetooth(host: self) { [weak self] js in self?.web.evaluateJavaScript(js, completionHandler: nil) }
        load()
    }

    private func text(_ name: String) -> String {
        let u = Bundle.main.resourceURL!.appendingPathComponent("web/" + name)
        return (try? String(contentsOf: u, encoding: .utf8)) ?? ""
    }
    private var starting = false
    private func load() { starting = true; web.loadSimulatedRequest(URLRequest(url: page), responseHTML: text("index.html")) }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        ble.pageReady()
        #if DEBUG
        SelfTest.run(webView, live: ble.live)
        #endif
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { ble.reset(); load() }
    func webView(_ webView: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard a.targetFrame?.isMainFrame ?? false else { return decisionHandler(.cancel) }
        if a.navigationType == .linkActivated, let u = a.request.url, u.scheme == "https" { UIApplication.shared.open(u); return decisionHandler(.cancel) }
        // Only the bundled page is shown. The page's own update check would load the web version, so a
        // reload or a jump to another address shows the bundled page again instead.
        if starting { starting = false; return decisionHandler(.allow) }
        decisionHandler(.cancel)
        if a.navigationType == .reload { load() }
    }

    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage, replyHandler: @escaping (Any?, String?) -> Void) {
        guard m.frameInfo.isMainFrame, let b = m.body as? [String: Any], let op = b["op"] as? String else { return replyHandler(nil, "bad call") }
        switch op {
        case "copy":
            UIPasteboard.general.string = b["text"] as? String ?? ""
            replyHandler(true, nil)
        case "awake":
            UIApplication.shared.isIdleTimerDisabled = true
            replyHandler(true, nil)
        case "save":
            let name = ((b["name"] as? String ?? "") as NSString).lastPathComponent
            let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Recordings", isDirectory: true)
            do {
                guard name.hasSuffix(".csv") else { throw CocoaError(.fileWriteInvalidFileName) }
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try (b["text"] as? String ?? "").write(to: dir.appendingPathComponent(name), atomically: true, encoding: .utf8)
                replyHandler(true, nil)
            } catch { replyHandler(nil, "NetworkError: " + error.localizedDescription) }
        case "live":
            replyHandler(ble.live.configure(b), nil)
        case "share":
            share(b, replyHandler)
        default:
            ble.call(op, b, replyHandler)
        }
    }

    private func share(_ b: [String: Any], _ reply: @escaping (Any?, String?) -> Void) {
        let name = ((b["name"] as? String ?? "") as NSString).lastPathComponent
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(name.isEmpty ? "recording.csv" : name)
        do { try (b["text"] as? String ?? "").write(to: u, atomically: true, encoding: .utf8) } catch { return reply(nil, "NetworkError: could not write the file") }
        let v = UIActivityViewController(activityItems: [u], applicationActivities: nil)
        v.completionWithItemsHandler = { type, done, _, err in
            if type != nil && !done && err == nil { return }  // one activity was cancelled, the sheet is still open
            try? FileManager.default.removeItem(at: u)
            if let err { reply(nil, "NetworkError: " + err.localizedDescription) } else { done ? reply(true, nil) : reply(nil, "AbortError: cancelled") }
        }
        present(v, animated: true)
    }
}
