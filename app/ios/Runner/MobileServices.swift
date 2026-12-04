import Flutter
import UIKit
import WebKit
import Security
import SafariServices

final class MobileServices: NSObject {
    private var channel: FlutterMethodChannel
    private weak var presenter: UIViewController?
    private var login: CloudLoginController?
    init(messenger: FlutterBinaryMessenger, presenter: UIViewController?) {
        channel = FlutterMethodChannel(name: "plate_studio/mobile", binaryMessenger: messenger)
        self.presenter = presenter
        super.init()
        channel.setMethodCallHandler { [weak self] call, result in
            guard let self else { return }
            switch call.method {
            case "cloudLogin":
                guard self.login == nil else { result(FlutterError(code: "busy", message: "Anmeldung bereits geöffnet", details: nil)); return }
                let region = (call.arguments as? [String: Any])?["region"] as? String ?? "GLOBAL"
                let callbackBase = (call.arguments as? [String: Any])?["callbackBase"] as? String ?? ""
                let controller = CloudLoginController(region: region, callbackBase: callbackBase) { [weak self] payload in
                    self?.login = nil
                    result(payload)
                }
                self.login = controller
                let host = self.presenter ?? UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
                guard let host else { self.login = nil; result(FlutterError(code: "window", message: "Anmeldefenster nicht verfügbar", details: nil)); return }
                host.present(UINavigationController(rootViewController: controller), animated: true)
            case "cloudFinish":
                self.login?.finish(call.arguments as? String); result(nil)
            case "secureRead", "secureWrite", "secureDelete", "signingRead", "signingWrite", "signingDelete", "cloudJobRead", "cloudJobWrite", "cloudJobDelete":
                let account = call.method.hasPrefix("signing") ? "signing" : call.method.hasPrefix("cloudJob") ? "pending-job" : "session"
                var query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "org.community.plateStudio.cloud", kSecAttrAccount as String: account]
                if call.method.hasSuffix("Read") {
                    query[kSecReturnData as String] = true
                    var item: CFTypeRef?
                    let status = SecItemCopyMatching(query as CFDictionary, &item)
                    if status == errSecItemNotFound { result(nil) }
                    else if status == errSecSuccess, let data = item as? Data { result(String(data: data, encoding: .utf8)) }
                    else { result(FlutterError(code: "keychain", message: "Anmeldedaten konnten nicht gelesen werden", details: status)) }
                } else if call.method.hasSuffix("Delete") {
                    let status = SecItemDelete(query as CFDictionary)
                    if status == errSecSuccess || status == errSecItemNotFound { result(nil) }
                    else { result(FlutterError(code: "keychain", message: "Anmeldedaten konnten nicht gelöscht werden", details: status)) }
                } else {
                    guard let text = call.arguments as? String, let data = text.data(using: .utf8) else { result(FlutterError(code: "data", message: "Ungültige Sitzung", details: nil)); return }
                    let attributes: [String: Any] = [kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
                    var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
                    if status == errSecItemNotFound { query.merge(attributes) { _, b in b }; status = SecItemAdd(query as CFDictionary, nil) }
                    if status == errSecSuccess { result(nil) }
                    else { result(FlutterError(code: "keychain", message: "Anmeldedaten konnten nicht sicher gespeichert werden", details: status)) }
                }
            default: result(FlutterMethodNotImplemented)
            }
        }
    }
}

final class CloudLoginController: UIViewController, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate, UIAdaptivePresentationControllerDelegate {
    private let region: String
    private let callbackBase: String
    private var completion: ((String?) -> Void)?
    private var web: WKWebView!
    init(region: String, callbackBase: String, completion: @escaping (String?) -> Void) {
        self.region = region; self.callbackBase = callbackBase; self.completion = completion
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Bambu-Konto anmelden"
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(cancel))
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(self, name: "wx")
        config.userContentController.addUserScript(WKUserScript(source: "window.wx={postMessage:function(m){window.webkit.messageHandlers.wx.postMessage(m);}};", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = self; web.uiDelegate = self
        // The official page uses BBL-Slicer to activate its desktop ticket bridge.
        web.customUserAgent = "Mozilla/5.0 (iPad; CPU OS 18_0 like Mac OS X) AppleWebKit/605.1.15 BBL-Slicer/v02.09.02.62 BambuStudioForIPad/0.3"
        view = UIView(); view.backgroundColor = .systemBackground
        web.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(web)
        NSLayoutConstraint.activate([
            web.leadingAnchor.constraint(equalTo:view.leadingAnchor), web.trailingAnchor.constraint(equalTo:view.trailingAnchor),
            web.topAnchor.constraint(equalTo:view.safeAreaLayoutGuide.topAnchor), web.bottomAnchor.constraint(equalTo:view.safeAreaLayoutGuide.bottomAnchor)
        ])
        web.load(URLRequest(url: URL(string: region == "CN" ? "https://bambulab.cn/zh-cn/sign-in" : "https://bambulab.com/de/sign-in")!))
    }
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); navigationController?.presentationController?.delegate = self }
    func finish(_ value: String?) {
        guard let done = completion else { return }; completion = nil
        web.configuration.userContentController.removeScriptMessageHandler(forName: "wx")
        if let presenter = navigationController?.presentingViewController { presenter.dismiss(animated:true) { done(value) } } else { done(value) }
    }
    @objc private func cancel() { finish(nil) }
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { finish(nil) }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        let origin = message.frameInfo.securityOrigin
        guard message.frameInfo.isMainFrame, origin.protocol == "https",
              ["bambulab.com", "bambulab.cn"].contains(where: { origin.host == $0 || origin.host.hasSuffix("." + $0) }) else { return }
        let data: Data?
        if let text = message.body as? String { data = text.data(using: .utf8) }
        else { data = try? JSONSerialization.data(withJSONObject: message.body) }
        guard let data, let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let command = json["command"] as? String else { return }
        if command == "user_login" || command == "user_ticket_login" { finish(String(data: data, encoding: .utf8)) }
        if command == "get_localhost_url", !callbackBase.isEmpty {
            let response: [String: Any] = ["command":command, "sequence_id":json["sequence_id"] ?? "", "response":["base_url":callbackBase,"result":"success"]]
            if let bytes = try? JSONSerialization.data(withJSONObject:response), let text = String(data:bytes,encoding:.utf8) { web.evaluateJavaScript("window.postMessage(\(text), '*');") }
        }
        if command == "thirdparty_login" || command == "new_webpage",
           let body = json["data"] as? [String:Any], let address = body["url"] as? String,
           let url = URL(string:address), url.scheme == "https" { present(SFSafariViewController(url:url),animated:true) }

    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil, navigationAction.request.url?.scheme == "https" { webView.load(navigationAction.request) }
        return nil
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let scheme = navigationAction.request.url?.scheme, scheme == "https" || scheme == "about" else { decisionHandler(.cancel); return }
        decisionHandler(.allow)
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard (error as NSError).code != NSURLErrorCancelled else { return }
        let alert = UIAlertController(title: "Anmeldung nicht erreichbar", message: "Prüfe deine Internetverbindung und versuche es erneut.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Erneut versuchen", style: .default) { _ in webView.reload() })
        alert.addAction(UIAlertAction(title: "Abbrechen", style: .cancel) { [weak self] _ in self?.cancel() })
        present(alert, animated: true)
    }
}
