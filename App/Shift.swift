import UIKit
import WebKit
import CoreLocation

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        window = UIWindow(frame: UIScreen.main.bounds)
        window?.backgroundColor = .black
        window?.rootViewController = ShiftController()
        window?.makeKeyAndVisible()
        return true
    }
}

/// Serves the files inside the app from shift://app/, a fixed address, so saved days always belong to the same place.
final class BundleFiles: NSObject, WKURLSchemeHandler {
    let types = ["html": "text/html", "woff2": "font/woff2", "png": "image/png"]
    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else { return }
        let name = url.lastPathComponent.isEmpty || url.lastPathComponent == "/" ? "index.html" : url.lastPathComponent
        let file = Bundle.main.bundleURL.appendingPathComponent("Web").appendingPathComponent(name)
        guard let data = try? Data(contentsOf: file) else { task.didFailWithError(URLError(.fileDoesNotExist)); return }
        let type = types[file.pathExtension] ?? "application/octet-stream"
        let head = ["Content-Type": type == "text/html" ? "text/html; charset=utf-8" : type, "Content-Length": "\(data.count)", "Access-Control-Allow-Origin": "*"]
        task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: head)!)
        task.didReceive(data)
        task.didFinish()
    }
    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}

final class ShiftController: UIViewController, WKNavigationDelegate, WKScriptMessageHandlerWithReply, CLLocationManagerDelegate {
    private var web: WKWebView!
    private let places = CLLocationManager()
    private var waiting: [(Any?, String?) -> Void] = []

    // Hands the page's share and location requests to iOS itself.
    private let bridge = """
    (()=>{
      const ask=(name,body)=>window.webkit.messageHandlers[name].postMessage(body);
      const def=(k,v)=>Object.defineProperty(navigator,k,{value:v,configurable:true});
      def('canShare',()=>true);
      def('share',async({files})=>{
        const list=await Promise.all([...files].map(f=>new Promise((ok,no)=>{const r=new FileReader();r.onload=()=>ok({name:f.name,data:r.result.split(',')[1]||''});r.onerror=no;r.readAsDataURL(f)})));
        const done=await ask('share',list);
        if(!done)throw new DOMException('Cancelled','AbortError');
      });
      def('geolocation',{getCurrentPosition:(ok,no)=>{ask('place',{}).then(p=>ok({coords:{latitude:p[0],longitude:p[1]}}),e=>no&&no(e))}});
    })();
    """

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        let setup = WKWebViewConfiguration()
        setup.setURLSchemeHandler(BundleFiles(), forURLScheme: "shift")
        setup.userContentController.addUserScript(WKUserScript(source: bridge, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        setup.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "share")
        setup.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "place")
        web = WKWebView(frame: .zero, configuration: setup)
        web.navigationDelegate = self
        web.isOpaque = false
        web.backgroundColor = .black
        web.scrollView.backgroundColor = .black
        web.scrollView.bounces = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.allowsLinkPreview = false
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { web.scrollView.topEdgeEffect.isHidden = true; web.scrollView.bottomEdgeEffect.isHidden = true }
        #endif
        web.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(web)
        NSLayoutConstraint.activate([ // starts under the status bar, which stays plain black
            web.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            web.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            web.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        places.delegate = self
        places.desiredAccuracy = kCLLocationAccuracyKilometer
        open()
    }

    private func open() { web.load(URLRequest(url: URL(string: "shift://app/index.html")!)) }

    // MARK: Messages from the page
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage, replyHandler: @escaping (Any?, String?) -> Void) {
        if message.name == "place" { findPlace(replyHandler); return }
        share(message.body as? [[String: String]] ?? [], replyHandler)
    }

    private func share(_ list: [[String: String]], _ reply: @escaping (Any?, String?) -> Void) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let files: [URL] = list.compactMap {
            guard let name = $0["name"], let text = $0["data"], let data = Data(base64Encoded: text) else { return nil }
            let file = folder.appendingPathComponent((name as NSString).lastPathComponent)
            return (try? data.write(to: file)) == nil ? nil : file
        }
        guard !files.isEmpty, files.count == list.count else { reply(nil, "The file couldn't be made"); return }
        let sheet = UIActivityViewController(activityItems: files, applicationActivities: nil)
        var answered = false
        sheet.completionWithItemsHandler = { _, done, _, _ in
            // Closing one of the sheet's own screens can call this first with done = false and the sheet still up
            guard !answered, done || sheet.presentingViewController == nil || sheet.isBeingDismissed else { return }
            answered = true
            reply(done, nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 60) { try? FileManager.default.removeItem(at: folder) }
        }
        sheet.popoverPresentationController?.sourceView = view
        present(sheet, animated: true)
    }

    private func findPlace(_ reply: @escaping (Any?, String?) -> Void) {
        waiting.append(reply)
        switch places.authorizationStatus {
        case .notDetermined: places.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: places.requestLocation()
        default: answer(nil)
        }
    }
    private func answer(_ spot: CLLocation?) {
        let all = waiting; waiting = []
        for reply in all {
            if let c = spot?.coordinate { reply([c.latitude, c.longitude], nil) } else { reply(nil, "No location") }
        }
    }
    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        guard !waiting.isEmpty else { return }
        switch m.authorizationStatus {
        case .notDetermined: break
        case .authorizedWhenInUse, .authorizedAlways: m.requestLocation()
        default: answer(nil)
        }
    }
    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) { answer(l.last) }
    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) { answer(nil) }

    // MARK: Pages
    func webView(_ w: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = action.request.url, ["http", "https"].contains(url.scheme ?? ""), action.targetFrame?.isMainFrame ?? true {
            UIApplication.shared.open(url); decisionHandler(.cancel); return // links open in Safari
        }
        decisionHandler(.allow)
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { open() }

    #if targetEnvironment(simulator)
    // Checks run by the build machine only; not part of the phone app.
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        guard let js = ProcessInfo.processInfo.environment["SHIFT_CHECK"] else { return }
        w.callAsyncJavaScript(js, arguments: [:], in: nil, in: .page) { r in
            let out = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("check.txt")
            var text = ""
            switch r { case .success(let v): text = "\(v ?? "nil")"; case .failure(let e): text = "FAILED \(e)" }
            try? text.write(to: out, atomically: true, encoding: .utf8)
        }
    }
    #endif
}
