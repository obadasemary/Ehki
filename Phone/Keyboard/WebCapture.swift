import EhkiKeyboard
import UIKit
import WebKit

@MainActor
final class WebCapture: NSObject, Capturing {
    var onAudio: (([Float]) -> Void)?
    var onEnded: (() -> Void)?
    private(set) var isReady = false
    private var isRunning = false
    private var web: WKWebView?
    private var pulse: Timer?
    private weak var host: UIView?
    #if targetEnvironment(simulator)
    private var clip = Clip()
    #endif

    func attach(to view: UIView) {
        host = view
        build()
    }

    func rebuild() {
        tearDown()
        build()
    }

    func start() {
        guard isReady, !isRunning else { return }
        isRunning = true
        pulse = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.web?.evaluateJavaScript("beat(); 0") }
        }
        #if targetEnvironment(simulator)
        clip = Clip()
        let script = "startSilence(); 0"
        #else
        let script = "startCapture(); 0"
        #endif
        web?.evaluateJavaScript(script) { [weak self] _, error in
            guard error != nil else { return }
            MainActor.assumeIsolated { self?.end() }
        }
    }

    func stop() {
        guard isRunning else { return }
        web?.evaluateJavaScript("stopCapture(); 0")
        rest()
    }

    func tearDown() {
        stop()
        web?.stopLoading()
        web?.configuration.userContentController.removeScriptMessageHandler(forName: "capture")
        web?.removeFromSuperview()
        web = nil
        isReady = false
    }

    private func build() {
        guard let host else { return }
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.add(Relay(self), name: "capture")
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: configuration)
        web.uiDelegate = self
        web.navigationDelegate = self
        web.alpha = 0.01
        web.isUserInteractionEnabled = false
        web.accessibilityElementsHidden = true
        host.insertSubview(web, at: 0)
        self.web = web
        web.loadHTMLString(Self.page, baseURL: URL(string: "https://ehki.invalid/"))
    }

    private func rest() {
        pulse?.invalidate()
        pulse = nil
        isRunning = false
    }

    private func end() {
        guard isRunning else { return }
        rest()
        onEnded?()
    }

    fileprivate func receive(_ body: [String: Any]) {
        switch body["type"] as? String {
        case "ready": isReady = true
        case "audio":
            guard isRunning, let text = body["data"] as? String, let data = Data(base64Encoded: text) else { return }
            #if targetEnvironment(simulator)
            onAudio?(clip.read(data.count / 2))
            #else
            onAudio?(data.withUnsafeBytes { $0.bindMemory(to: Int16.self).map { Float($0) / 32_768 } })
            #endif
        case "ended": end()
        default: break
        }
    }

    private static let page = """
    <!doctype html><html><head><meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'"></head><body><script>
    const post = message => window.webkit.messageHandlers.capture.postMessage(message);
    const encode = samples => {
      const bytes = new Uint8Array(samples.buffer, 0, samples.length * 2);
      let text = '';
      for (let i = 0; i < bytes.length; i += 0x8000) text += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
      return btoa(text);
    };
    let last = performance.now();
    window.beat = () => { last = performance.now(); };
    let stopper = () => {};
    window.stopCapture = () => stopper();
    window.startSilence = () => {
      const timer = setInterval(() => post({ type: 'audio', data: encode(new Int16Array(800)) }), 50);
      stopper = () => clearInterval(timer);
    };
    window.startCapture = async () => {
      let over = false, stream, context, source, processor, sink, watch;
      const session = navigator.audioSession;
      const before = session?.type ?? 'auto';
      const clean = () => {
        if (over) return;
        over = true;
        clearInterval(watch);
        if (processor) { processor.onaudioprocess = null; processor.disconnect(); }
        source?.disconnect();
        sink?.disconnect();
        stream?.getTracks().forEach(track => track.stop());
        context?.close().catch(() => {});
        try { if (session) session.type = before; } catch (_) {}
      };
      const broke = reason => { if (!over) { clean(); post({ type: 'ended', reason }); } };
      stopper = clean;
      try {
        try { if (session) session.type = 'play-and-record'; } catch (_) {}
        stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true } });
        if (over) { stream.getTracks().forEach(track => track.stop()); return; }
        stream.getAudioTracks()[0].onended = () => broke('track ended');
        context = new AudioContext({ latencyHint: 'interactive' });
        await context.resume();
        processor = context.createScriptProcessor(1024, 1, 1);
        sink = context.createGain();
        sink.gain.value = 0;
        processor.connect(sink);
        sink.connect(context.destination);
        source = context.createMediaStreamSource(stream);
        source.connect(processor);
        context.onstatechange = () => { if (context.state !== 'running') broke('context ' + context.state); };
        if (session) session.onstatechange = () => { if (session.state === 'interrupted') broke('interrupted'); };
        last = performance.now();
        watch = setInterval(() => { if (performance.now() - last > 3000) broke('keyboard silent'); }, 500);
        const step = context.sampleRate / 16000;
        let position = 0, sum = 0, count = 0;
        processor.onaudioprocess = event => {
          const input = event.inputBuffer.getChannelData(0);
          const output = new Int16Array(Math.ceil(input.length / step) + 1);
          let written = 0;
          for (const sample of input) {
            sum += sample; count += 1; position += 1;
            if (position >= step) {
              position -= step;
              output[written++] = Math.max(-1, Math.min(1, sum / count)) * 32767;
              sum = 0; count = 0;
            }
          }
          if (written > 0) post({ type: 'audio', data: encode(output.slice(0, written)) });
        };
      } catch (error) {
        if (over) return;
        clean();
        post({ type: 'ended', reason: error.name });
      }
    };
    post({ type: 'ready' });
    </script></body></html>
    """
}

extension WebCapture: WKUIDelegate {
    func webView(
        _: WKWebView, requestMediaCapturePermissionFor _: WKSecurityOrigin, initiatedByFrame _: WKFrameInfo, type: WKMediaCaptureType,
        decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void
    ) {
        decisionHandler(type == .microphone ? .grant : .deny)
    }
}

extension WebCapture: WKNavigationDelegate {
    func webViewWebContentProcessDidTerminate(_: WKWebView) {
        isReady = false
        if isRunning { end() } else { rebuild() }
    }
}

private final class Relay: NSObject, WKScriptMessageHandler {
    weak var target: WebCapture?

    init(_ target: WebCapture) { self.target = target }

    func userContentController(_: WKUserContentController, didReceive message: WKScriptMessage) {
        if let body = message.body as? [String: Any] { target?.receive(body) }
    }
}
