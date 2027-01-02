import UIKit
import WebKit

@MainActor
final class WebCapture: NSObject, WKUIDelegate, WKNavigationDelegate, WKScriptMessageHandler {
    var onReady: (() -> Void)?
    var onStarted: (() -> Void)?
    var onAudio: (([Float]) -> Void)?
    var onEnded: ((String) -> Void)?
    private(set) var ready = false
    private(set) var capturing = false
    private var web: WKWebView?
    private var pulse: Timer?
    private weak var host: UIView?

    func attach(to view: UIView) {
        host = view
        build()
    }

    func rebuild() {
        tearDown()
        build()
    }

    private func build() {
        guard let host else { return }
        ready = false
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.websiteDataStore = .nonPersistent()
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: configuration)
        configuration.userContentController.add(Relay(self), name: "capture")
        web.uiDelegate = self
        web.navigationDelegate = self
        web.alpha = 0.01
        web.isUserInteractionEnabled = false
        web.accessibilityElementsHidden = true
        host.insertSubview(web, at: 0)
        self.web = web
        web.loadHTMLString(Self.page, baseURL: URL(string: "https://ehki-trial.invalid/"))
    }

    func start() {
        run("startCapture(); 0")
    }

    func startWithoutMicrophone(seconds: Int, speed: Double) {
        run("startSilence(\(seconds * 16000), \(speed)); 0")
    }

    private func run(_ script: String) {
        guard ready, !capturing else { return }
        capturing = true
        pulse = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.web?.evaluateJavaScript("beat(); 0") }
        }
        web?.evaluateJavaScript(script) { [weak self] _, error in
            guard let error else { return }
            MainActor.assumeIsolated { self?.end("start failed \((error as NSError).code)") }
        }
    }

    func stop() {
        guard capturing else { return }
        web?.evaluateJavaScript("stopCapture(); 0")
        end("stopped")
    }

    func tearDown() {
        stop()
        web?.stopLoading()
        web?.configuration.userContentController.removeScriptMessageHandler(forName: "capture")
        web?.removeFromSuperview()
        web = nil
        ready = false
    }

    private func end(_ reason: String) {
        pulse?.invalidate()
        pulse = nil
        guard capturing else { return }
        capturing = false
        onEnded?(reason)
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        switch type {
        case "ready":
            ready = true
            onReady?()
        case "started":
            onStarted?()
        case "audio":
            guard capturing, let text = body["data"] as? String, let data = Data(base64Encoded: text) else { return }
            onAudio?(data.withUnsafeBytes { $0.bindMemory(to: Int16.self).map { Float($0) / 32768 } })
        case "ended":
            end(body["reason"] as? String ?? "unknown")
        default:
            break
        }
    }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(type == .microphone ? .grant : .deny)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        Journal.shared.add("web process closed")
        end("web process closed")
        rebuild()
    }

    private static let page = """
    <!doctype html><html><body><script>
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
    window.startSilence = (total, speed) => {
      let sent = 0;
      const began = performance.now();
      const timer = setInterval(() => {
        const due = Math.min(total, Math.floor((performance.now() - began) * 16 * speed));
        while (sent < due) {
          const size = Math.min(341, due - sent);
          post({ type: 'audio', data: encode(new Int16Array(size)) });
          sent += size;
        }
        if (sent >= total) { clearInterval(timer); post({ type: 'ended', reason: 'clip' }); }
      }, 20);
      stopper = () => clearInterval(timer);
      post({ type: 'started' });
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
        post({ type: 'started' });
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

private final class Relay: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?

    init(_ target: WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}
