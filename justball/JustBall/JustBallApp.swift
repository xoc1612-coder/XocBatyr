import SwiftUI
import WebKit
import Network
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    static var orientationMask: UIInterfaceOrientationMask = .portrait

    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        AppDelegate.orientationMask
    }
}

@main
struct JustBallApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            GameView()
                .ignoresSafeArea()
                .preferredColorScheme(.dark)
        }
    }
}

private struct GameView: UIViewRepresentable {
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        private let server = LocalServer()

        // Игра просит повернуть экран: матч — горизонтально, меню — вертикально.
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "jbOrient", let value = message.body as? String, let web = message.webView else { return }
            let mask: UIInterfaceOrientationMask = value == "landscape" ? .landscape : .portrait
            DispatchQueue.main.async { Coordinator.apply(mask, to: web) }
        }

        private static func apply(_ mask: UIInterfaceOrientationMask, to web: WKWebView) {
            AppDelegate.orientationMask = mask
            guard let window = web.window else { return }
            if #available(iOS 16.0, *) {
                var controller = window.rootViewController
                while let presented = controller?.presentedViewController { controller = presented }
                controller?.setNeedsUpdateOfSupportedInterfaceOrientations()
                window.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: mask))
            } else {
                let target: UIInterfaceOrientation = mask.contains(.landscape) ? .landscapeRight : .portrait
                UIDevice.current.setValue(target.rawValue, forKey: "orientation")
                UIViewController.attemptRotationToDeviceOrientation()
            }
        }

        func attach(to web: WKWebView) {
            server.start { [weak web] port in
                DispatchQueue.main.async {
                    guard let web else { return }
                    if let port, let url = URL(string: "http://127.0.0.1:\(port)/index.html") {
                        web.load(URLRequest(url: url))
                        return
                    }
                    if let fallback = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "web") {
                        web.loadFileURL(fallback, allowingReadAccessTo: fallback.deletingLastPathComponent())
                    }
                }
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {}
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {}
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "jbOrient")
        config.userContentController = controller
        let web = WKWebView(frame: .zero, configuration: config)
        web.scrollView.bounces = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.isOpaque = false
        web.backgroundColor = UIColor(red: 0.03, green: 0.05, blue: 0.09, alpha: 1)
        web.navigationDelegate = context.coordinator
        context.coordinator.attach(to: web)
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {}
}

private final class LocalServer {
    private let queue = DispatchQueue(label: "justball.http")
    private var listener: NWListener?
    private let root: URL? = Bundle.main.resourceURL?.appendingPathComponent("web")

    func start(ready: @escaping (UInt16?) -> Void) {
        do {
            let listener = try NWListener(using: .tcp, on: .any)
            self.listener = listener
            listener.stateUpdateHandler = { [weak listener] state in
                switch state {
                case .ready:
                    ready(listener?.port?.rawValue)
                case .failed, .cancelled:
                    ready(nil)
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                self?.handle(connection)
            }
            listener.start(queue: queue)
        } catch {
            ready(nil)
        }
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { [weak self] data, _, _, _ in
            guard let self, let data, let request = String(data: data, encoding: .utf8) else {
                connection.cancel()
                return
            }
            let firstLine = request.components(separatedBy: "\r\n").first ?? ""
            let parts = firstLine.components(separatedBy: " ")
            let method = parts.first ?? ""
            var path = parts.count > 1 ? parts[1] : "/"
            if let query = path.firstIndex(of: "?") { path = String(path[..<query]) }
            if path == "/" { path = "/index.html" }
            guard method == "GET" || method == "HEAD" else {
                self.send(connection, status: "405 Method Not Allowed", body: Data())
                return
            }
            if let body = self.file(for: path) {
                self.send(connection, status: "200 OK", body: body, path: path, head: method == "HEAD")
            } else {
                self.send(connection, status: "404 Not Found", body: Data("Not found".utf8), path: "/404.txt")
            }
        }
    }

    private func file(for path: String) -> Data? {
        guard let root else { return nil }
        let cleaned = path.removingPercentEncoding ?? path
        guard !cleaned.contains("..") else { return nil }
        let relative = String(cleaned.drop(while: { $0 == "/" }))
        let url = root.appendingPathComponent(relative)
        if FileManager.default.fileExists(atPath: url.path), let data = try? Data(contentsOf: url) {
            return data
        }
        return try? Data(contentsOf: url.appendingPathComponent("index.html"))
    }

    private func mime(for path: String) -> String {
        switch (path as NSString).pathExtension.lowercased() {
        case "html", "htm": return "text/html; charset=utf-8"
        case "js", "mjs": return "application/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json": return "application/json; charset=utf-8"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "svg": return "image/svg+xml"
        case "webp": return "image/webp"
        case "woff": return "font/woff"
        case "woff2": return "font/woff2"
        case "mp3": return "audio/mpeg"
        case "ogg": return "audio/ogg"
        case "wav": return "audio/wav"
        case "ico": return "image/x-icon"
        default: return "application/octet-stream"
        }
    }

    private func send(_ connection: NWConnection, status: String, body: Data, path: String = "/", head: Bool = false) {
        var header = "HTTP/1.1 \(status)\r\n"
        header += "Content-Type: \(mime(for: path))\r\n"
        header += "Content-Length: \(body.count)\r\n"
        header += "Cache-Control: no-store\r\n"
        header += "Connection: close\r\n\r\n"
        var payload = Data(header.utf8)
        if !head { payload.append(body) }
        connection.send(content: payload, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
}
