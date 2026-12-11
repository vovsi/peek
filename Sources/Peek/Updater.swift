import AppKit

/// Self-update from source: compares the commit the app was built from with the tip of the
/// remote branch, and on request clones/pulls it, rebuilds and swaps the installed bundle.
final class Updater {
    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(commit: String)
        case updating
        case failed(String)
        case notConfigured
    }

    static let shared = Updater()

    var onChange: (() -> Void)?
    /// Called when a periodic check finds a commit the user has not been told about yet.
    var onNewUpdate: ((String) -> Void)?

    private(set) var state: State = .idle {
        didSet { onChange?() }
    }

    let localCommit = Bundle.main.object(forInfoDictionaryKey: "PeekGitCommit") as? String ?? ""
    let branch = Bundle.main.object(forInfoDictionaryKey: "PeekGitBranch") as? String ?? ""
    let remote = Bundle.main.object(forInfoDictionaryKey: "PeekGitRemote") as? String ?? ""

    private var timer: Timer?
    private let queue = DispatchQueue(label: "peek.updater")
    private let checkInterval: TimeInterval = 3 * 60 * 60

    private var isConfigured: Bool { !localCommit.isEmpty && !branch.isEmpty && !remote.isEmpty }

    private var supportDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Peek", isDirectory: true)
    }

    private var logURL: URL {
        FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs/Peek/update.log")
    }

    func startPeriodicChecks() {
        guard isConfigured else {
            state = .notConfigured
            return
        }
        check(userInitiated: false)
        timer = Timer.scheduledTimer(withTimeInterval: checkInterval, repeats: true) { [weak self] _ in
            self?.check(userInitiated: false)
        }
    }

    func check(userInitiated: Bool) {
        guard isConfigured else {
            state = .notConfigured
            return
        }
        if state == .checking || state == .updating { return }
        state = .checking
        queue.async { [self] in
            let result = run(["git", "ls-remote", "--heads", remote, "refs/heads/\(branch)"], timeout: 30)
            let remoteCommit = result.output.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
            DispatchQueue.main.async { [self] in
                guard result.status == 0, !remoteCommit.isEmpty else {
                    state = userInitiated ? .failed(L10n.t("update.error.check")) : .idle
                    return
                }
                if remoteCommit == localCommit {
                    state = .upToDate
                    return
                }
                state = .available(commit: remoteCommit)
                if !userInitiated, Settings.shared.announcedUpdateCommit != remoteCommit {
                    Settings.shared.announcedUpdateCommit = remoteCommit
                    onNewUpdate?(remoteCommit)
                }
            }
        }
    }

    func installUpdate() {
        guard isConfigured, state != .updating else { return }
        state = .updating
        queue.async { [self] in
            do {
                let app = try buildLatest()
                DispatchQueue.main.async { self.relaunch(into: app) }
            } catch {
                DispatchQueue.main.async { self.state = .failed(error.localizedDescription) }
            }
        }
    }

    // MARK: - Build

    private struct UpdateError: LocalizedError {
        let errorDescription: String?
    }

    private func buildLatest() throws -> URL {
        try FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(
            at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: logURL)

        let source = supportDir.appendingPathComponent("source").path
        let steps: [(args: [String], timeout: TimeInterval)]
        if FileManager.default.fileExists(atPath: source + "/.git") {
            steps = [
                (["git", "-C", source, "remote", "set-url", "origin", remote], 10),
                (["git", "-C", source, "fetch", "origin", branch], 120),
                (["git", "-C", source, "checkout", "-B", branch, "FETCH_HEAD"], 30),
                (["git", "-C", source, "reset", "--hard", "FETCH_HEAD"], 30),
                (["git", "-C", source, "clean", "-fd"], 30),
            ]
        } else {
            try? FileManager.default.removeItem(atPath: source)
            steps = [(["git", "clone", "--branch", branch, "--single-branch", remote, source], 300)]
        }

        for step in steps + [(["/bin/bash", source + "/scripts/build-app.sh"], 1200)] {
            let result = run(step.args, cwd: source, timeout: step.timeout)
            guard result.status == 0 else {
                throw UpdateError(errorDescription: L10n.t("update.error.build", logURL.path))
            }
        }

        let app = URL(fileURLWithPath: source).appendingPathComponent("build/Peek.app")
        guard FileManager.default.fileExists(atPath: app.path) else {
            throw UpdateError(errorDescription: L10n.t("update.error.build", logURL.path))
        }
        return app
    }

    /// Waits for this process to exit, swaps the bundle in place and launches the new one.
    private func relaunch(into newApp: URL) {
        let target = Bundle.main.bundlePath
        let script = """
        while /bin/kill -0 "$1" 2>/dev/null; do /bin/sleep 0.2; done
        /bin/rm -rf "$2.old"
        if /bin/mv "$2" "$2.old" && /usr/bin/ditto "$3" "$2"; then
            /bin/rm -rf "$2.old"
        else
            /bin/rm -rf "$2"; /bin/mv "$2.old" "$2"
        fi
        /usr/bin/open "$2"
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", script, "peek-update",
                             String(ProcessInfo.processInfo.processIdentifier), target, newApp.path]
        do {
            try process.run()
            NSApp.terminate(nil)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    // MARK: - Process

    private func run(_ args: [String], cwd: String? = nil, timeout: TimeInterval) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = args
        if let cwd, FileManager.default.fileExists(atPath: cwd) {
            process.currentDirectoryURL = URL(fileURLWithPath: cwd)
        }
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin"
        env["GIT_TERMINAL_PROMPT"] = "0"
        env["GIT_SSH_COMMAND"] = "ssh -o BatchMode=yes"
        process.environment = env

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice

        var data = Data()
        let reader = DispatchGroup()
        reader.enter()
        DispatchQueue.global().async {
            data = pipe.fileHandleForReading.readDataToEndOfFile()
            reader.leave()
        }

        do {
            try process.run()
        } catch {
            pipe.fileHandleForWriting.closeFile()
            reader.wait()
            log("$ \(args.joined(separator: " "))\n\(error)\n")
            return (-1, "")
        }

        let deadline = DispatchTime.now() + timeout
        DispatchQueue.global().asyncAfter(deadline: deadline) {
            if process.isRunning { process.terminate() }
        }
        process.waitUntilExit()
        reader.wait()

        let output = String(decoding: data, as: UTF8.self)
        log("$ \(args.joined(separator: " "))\n\(output)\n[exit \(process.terminationStatus)]\n")
        return (process.terminationStatus, output)
    }

    private func log(_ text: String) {
        guard let handle = try? FileHandle(forWritingTo: logURL) else { return }
        handle.seekToEndOfFile()
        handle.write(Data(text.utf8))
        try? handle.close()
    }
}
