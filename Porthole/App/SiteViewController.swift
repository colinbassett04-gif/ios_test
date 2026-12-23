import SwiftUI
import UIKit
import WebKit

final class SiteViewController: UIViewController {
    private var web: WKWebView?
    private var home: URL?
    private var watchers: [NSKeyValueObservation] = []
    private var downloads: [WKDownload: URL] = [:]

    private let topBar = UIView()
    private let progress = UIProgressView(progressViewStyle: .bar)
    private let toast = UILabel()
    private var errorView: UIView?
    private var failedURL: URL?
    private var cornerTaps = 0
    private var lastCornerTap: CFTimeInterval = 0
    private var toastTimer: Timer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        topBar.backgroundColor = .systemBackground
        for v in [topBar, progress] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        progress.trackTintColor = .clear
        progress.isHidden = true
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: view.topAnchor),
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topBar.bottomAnchor.constraint(equalTo: safe.topAnchor),
            progress.topAnchor.constraint(equalTo: safe.topAnchor),
            progress.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            progress.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        toast.font = .preferredFont(forTextStyle: .subheadline)
        toast.textColor = .white
        toast.backgroundColor = UIColor.black.withAlphaComponent(0.82)
        toast.textAlignment = .center
        toast.layer.cornerRadius = 12
        toast.clipsToBounds = true
        toast.alpha = 0
        view.addSubview(toast)

        // Three taps in the top-left corner bring the site picker back. Taps are counted
        // by hand because the system's own triple tap demands a very quick rhythm.
        let corner = UITapGestureRecognizer(target: self, action: #selector(cornerTapped))
        corner.cancelsTouchesInView = false
        corner.delegate = self
        view.addGestureRecognizer(corner)

        if let site = Settings.site { show(site) }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if home == nil { openSetup() }
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (1, 1, 1, 1)
        let c = (topBar.backgroundColor ?? .systemBackground).resolvedColor(with: traitCollection)
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        return r * 0.299 + g * 0.587 + b * 0.114 > 0.55 ? .darkContent : .lightContent
    }

    // MARK: Site

    /// A fresh web view per site, so "back" never leads to the previous one.
    private func show(_ url: URL) {
        home = url
        hideError()
        watchers = []
        web?.removeFromSuperview()

        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.preferences.isElementFullscreenEnabled = true
        let w = WKWebView(frame: .zero, configuration: config)
        w.navigationDelegate = self
        w.uiDelegate = self
        w.allowsBackForwardNavigationGestures = true
        w.allowsLinkPreview = false
        w.translatesAutoresizingMaskIntoConstraints = false
        view.insertSubview(w, at: 0)
        NSLayoutConstraint.activate([
            w.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            w.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            w.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            w.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        let refresh = UIRefreshControl()
        refresh.addTarget(self, action: #selector(pulled), for: .valueChanged)
        w.scrollView.refreshControl = refresh
        w.scrollView.alwaysBounceVertical = true

        watchers = [
            w.observe(\.estimatedProgress) { [weak self] w, _ in
                MainActor.assumeIsolated { self?.updateProgress(w) }
            },
            w.observe(\.themeColor) { [weak self] w, _ in
                MainActor.assumeIsolated { self?.tintTop(w) }
            },
            w.observe(\.underPageBackgroundColor) { [weak self] w, _ in
                MainActor.assumeIsolated { self?.tintTop(w) }
            }
        ]
        web = w
        w.load(URLRequest(url: url))
    }

    private func updateProgress(_ w: WKWebView) {
        let p = Float(w.estimatedProgress)
        progress.isHidden = p >= 1 || !w.isLoading
        progress.setProgress(p, animated: p > progress.progress)
    }

    private func tintTop(_ w: WKWebView) {
        topBar.backgroundColor = w.themeColor ?? w.underPageBackgroundColor ?? .systemBackground
        setNeedsStatusBarAppearanceUpdate()
    }

    @objc private func pulled() {
        guard let w = web else { return }
        if w.url == nil, let home { w.load(URLRequest(url: home)) } else { w.reload() }
    }

    private func finished() {
        progress.isHidden = true
        web?.scrollView.refreshControl?.endRefreshing()
    }

    // MARK: Site picker

    @objc private func cornerTapped() {
        let now = CACurrentMediaTime()
        cornerTaps = now - lastCornerTap < 0.8 ? cornerTaps + 1 : 1
        lastCornerTap = now
        guard cornerTaps == 3 else { return }
        cornerTaps = 0
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        openSetup()
    }

    @objc private func openSetup() {
        guard presentedViewController == nil else { return }
        view.endEditing(true)
        var clearedData = false
        let setup = SetupView(
            canCancel: home != nil,
            onOpen: { [weak self] url, block in
                guard let self else { return }
                Settings.blockOutside = block
                let changed = url != self.home || clearedData || self.errorView != nil
                Settings.site = url
                if changed { self.show(url) }
                self.dismiss(animated: true)
            },
            onCancel: { [weak self] in
                self?.dismiss(animated: true)
                if clearedData { self?.web?.reload() }
            },
            onCleared: { clearedData = true },
            address: home?.absoluteString ?? "",
            blockOutside: Settings.blockOutside)
        present(UIHostingController(rootView: setup), animated: true)
    }

    // MARK: Messages

    private func say(_ text: String) {
        toast.text = text
        let fit = toast.sizeThatFits(CGSize(width: view.bounds.width - 80, height: 40))
        toast.bounds.size = CGSize(width: min(view.bounds.width - 40, fit.width + 32), height: 40)
        toast.center = CGPoint(x: view.bounds.midX,
                               y: view.bounds.height - view.safeAreaInsets.bottom - 48)
        view.bringSubviewToFront(toast)
        toast.layer.removeAllAnimations()
        toast.alpha = 1
        UIAccessibility.post(notification: .announcement, argument: text)
        toastTimer?.invalidate()
        toastTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                UIView.animate(withDuration: 0.4) { self?.toast.alpha = 0 }
            }
        }
    }

    private func showError(_ error: NSError) {
        // Cancelled loads and downloads are not failures
        if error.code == NSURLErrorCancelled || (error.domain == "WebKitErrorDomain" && error.code == 102) {
            return
        }
        failedURL = (error.userInfo[NSURLErrorFailingURLErrorKey] as? URL) ?? home
        hideError()

        let title = UILabel()
        title.text = "Couldn't open the site"
        title.font = .preferredFont(forTextStyle: .title2)
        let detail = UILabel()
        detail.text = error.localizedDescription
        detail.font = .preferredFont(forTextStyle: .body)
        detail.textColor = .secondaryLabel
        for l in [title, detail] {
            l.numberOfLines = 0
            l.textAlignment = .center
        }
        let again = UIButton(configuration: .borderedProminent())
        again.setTitle("Try again", for: .normal)
        again.addTarget(self, action: #selector(retry), for: .touchUpInside)
        let change = UIButton(configuration: .plain())
        change.setTitle("Change site", for: .normal)
        change.addTarget(self, action: #selector(openSetup), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [title, detail, again, change])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        let cover = UIView()
        cover.backgroundColor = .systemBackground
        cover.translatesAutoresizingMaskIntoConstraints = false
        cover.addSubview(stack)
        view.addSubview(cover)
        NSLayoutConstraint.activate([
            cover.topAnchor.constraint(equalTo: view.topAnchor),
            cover.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            cover.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            cover.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.centerYAnchor.constraint(equalTo: cover.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: cover.leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(equalTo: cover.trailingAnchor, constant: -32)
        ])
        errorView = cover
    }

    private func hideError() {
        errorView?.removeFromSuperview()
        errorView = nil
    }

    @objc private func retry() {
        hideError()
        if let url = failedURL ?? home { web?.load(URLRequest(url: url)) }
    }

    /// Follows the picker's setting for a link that leaves the site.
    private func leave(to url: URL) {
        if Settings.blockOutside {
            say("Blocked link to \(url.host ?? "another site")")
        } else {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - Corner gesture

extension SiteViewController: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        let p = touch.location(in: view)
        return p.x < 90 && p.y < view.safeAreaInsets.top + 80
    }

    func gestureRecognizer(_ g: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}

// MARK: - Staying on the site

extension SiteViewController: WKNavigationDelegate {
    func webView(_ webView: WKWebView,
                 decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url else { return .cancel }
        let scheme = url.scheme?.lowercased() ?? ""

        if ["mailto", "tel", "sms", "facetime"].contains(scheme) {
            if action.navigationType == .linkActivated { await UIApplication.shared.open(url) }
            return .cancel
        }
        // Frames inside the page (video players and so on) load normally
        if let frame = action.targetFrame, !frame.isMainFrame { return .allow }
        guard ["http", "https", "about", "blob", "data"].contains(scheme) else { return .cancel }
        if action.shouldPerformDownload { return .download }
        // Links that ask for a new window go to createWebViewWith below
        if action.targetFrame == nil { return .allow }

        // Only tapped links count as leaving. Redirects are allowed, so that logins
        // that pass through another address keep working.
        if action.navigationType == .linkActivated, scheme.hasPrefix("http"),
           !SiteRules.sameSite(url, home), !SiteRules.sameSite(url, webView.url) {
            leave(to: url)
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        response.canShowMIMEType ? .allow : .download
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) { hideError() }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finished() }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finished()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        finished()
        showError(error as NSError)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction,
                 didBecome download: WKDownload) { download.delegate = self }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse,
                 didBecome download: WKDownload) { download.delegate = self }
}

// MARK: - Pop-ups and page alerts

extension SiteViewController: WKUIDelegate {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = action.request.url, url.scheme?.hasPrefix("http") == true else { return nil }
        if SiteRules.sameSite(url, home) || SiteRules.sameSite(url, webView.url) {
            webView.load(action.request)
        } else {
            leave(to: url)
        }
        return nil
    }

    private var top: UIViewController {
        var v: UIViewController = self
        while let next = v.presentedViewController, !next.isBeingDismissed { v = next }
        return v
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            let a = UIAlertController(title: frame.securityOrigin.host, message: message, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "OK", style: .default) { _ in done.resume() })
            top.present(a, animated: true)
        }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            let a = UIAlertController(title: frame.securityOrigin.host, message: message, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in done.resume(returning: false) })
            a.addAction(UIAlertAction(title: "OK", style: .default) { _ in done.resume(returning: true) })
            top.present(a, animated: true)
        }
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? {
        await withCheckedContinuation { (done: CheckedContinuation<String?, Never>) in
            let a = UIAlertController(title: frame.securityOrigin.host, message: prompt, preferredStyle: .alert)
            a.addTextField { $0.text = defaultText }
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in done.resume(returning: nil) })
            a.addAction(UIAlertAction(title: "OK", style: .default) { _ in
                done.resume(returning: a.textFields?.first?.text ?? "")
            })
            top.present(a, animated: true)
        }
    }
}

// MARK: - Downloads

extension SiteViewController: WKDownloadDelegate {
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                  suggestedFilename: String) async -> URL? {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent((suggestedFilename as NSString).lastPathComponent)
        downloads[download] = file
        say("Downloading \(suggestedFilename)")
        return file
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let file = downloads.removeValue(forKey: download) else { return }
        let share = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        share.popoverPresentationController?.sourceView = view
        share.popoverPresentationController?.sourceRect =
            CGRect(x: view.bounds.midX, y: view.bounds.maxY - 60, width: 1, height: 1)
        top.present(share, animated: true)
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        downloads[download] = nil
        say("Download failed")
    }
}
