import AppKit

enum Reopening {
    private static let script = """
    while /bin/kill -0 "$1" 2>/dev/null; do /bin/sleep 0.2; done
    exec /usr/bin/open "$2"
    """

    static func process(after pid: pid_t, app: URL) -> Process {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", script, "sh", String(pid), app.path]
        return process
    }

    @MainActor
    static func start() {
        guard (try? process(after: getpid(), app: Bundle.main.bundleURL).run()) != nil else { return }
        NSApp.terminate(nil)
    }
}
