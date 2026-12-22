// The app that Mac friends get. It shows a small window while the `bar` script installs, updates and
// starts BAR, or joins a LAN match when the friend opens a .barmatch file. All the work is in `bar`.
import AppKit
import Network
import SwiftUI

struct Match: Decodable {
    let map: String, ip: String, friends: [String]
}

@MainActor
final class Launcher: NSObject, NSApplicationDelegate, NSWindowDelegate, ObservableObject {
    @Published var status = "Getting ready"
    @Published var progress: Double?  // nil while the end isn't known
    @Published var match: Match?  // set while the friend picks a name
    @Published var problem: String?

    let home = ProcessInfo.processInfo.environment["BAR_HOME"].map { URL(filePath: $0) }
        ?? URL.applicationSupportDirectory.appending(path: "BAR-Metal")
    let version = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
    let stayAwake = ProcessInfo.processInfo.beginActivity(
        options: [.userInitiated, .idleSystemSleepDisabled], reason: "Installing or running BAR")
    var window: NSWindow!
    var openedFile = false
    var script: Process?
    var output = ""
    var tryAgain: () -> Void = {}

    // MARK: Starting

    func applicationWillFinishLaunching(_: Notification) {
        let content = NSHostingController(rootView: LauncherView(launcher: self))
        content.sizingOptions = .preferredContentSize
        window = NSWindow(contentViewController: content)
        window.title = "Beyond All Reason"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.delegate = self
        setVisible(true)

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                // The game is on screen, so get out of its way.
                guard let self, self.problem == nil, self.match == nil, self.game?.isActive == true else { return }
                self.setVisible(false)
            }
        }
    }

    func application(_: NSApplication, open files: [URL]) {
        setVisible(true)
        openedFile = true
        do {
            let data = try Data(contentsOf: files[0])
            match = try JSONDecoder().decode(Match.self, from: data)
            // The script gets a copy: macOS lets only this app read the file if it is in the Downloads folder.
            try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
            try data.write(to: home.appending(path: "join.barmatch"))
            problem = nil
        } catch {
            tryAgain = { [weak self] in self?.play() }
            problem = "\(files[0].lastPathComponent) is not a BAR match file."
        }
    }

    func applicationDidFinishLaunching(_: Notification) {
        copyIntoApplications()
        if !openedFile { play() }
    }

    func play() {
        run(["play"])
    }

    func join(as name: String) {
        guard let match else { return }
        self.match = nil
        problem = nil
        Task {
            await askForLocalNetwork(match.ip)
            run(["join", home.appending(path: "join.barmatch").path, "--name", name])
        }
    }

    /// Opened straight from the download: put a copy into Applications, so it is still there tomorrow and
    /// macOS knows which app opens .barmatch files.
    func copyIntoApplications() {
        let app = Bundle.main.bundleURL, files = FileManager.default
        let folders = [URL(filePath: "/Applications"), URL.homeDirectory.appending(path: "Applications")]
        guard !folders.contains(where: { app.path.hasPrefix($0.path + "/") }) else { return }
        for folder in folders {
            let copy = folder.appending(path: app.lastPathComponent)
            if Bundle(url: copy)?.infoDictionary?["CFBundleVersion"] as? String == version { return }
            do {
                try files.createDirectory(at: folder, withIntermediateDirectories: true)
                if files.fileExists(atPath: copy.path) { try files.removeItem(at: copy) }
                try files.copyItem(at: app, to: copy)
                try clearDownloadMark(copy)
                LSRegisterURL(copy as CFURL, true)
                return
            } catch { continue }  // no permission: try the next folder, and without a copy it runs from here
        }
    }

    /// macOS marks files from the internet, and every marked program needs its own approval. The user has
    /// approved this app by opening it, so its own parts don't have to ask again.
    func clearDownloadMark(_ item: URL) throws {
        try execute("/usr/bin/xattr", "-dr", "com.apple.quarantine", item.path)
    }

    /// macOS asks before an app may talk to other devices in the network and blocks it until then. Trigger
    /// the question now, because nobody would see it behind the full-screen game.
    func askForLocalNetwork(_ ip: String) async {
        let connection = NWConnection(host: NWEndpoint.Host(ip), port: 8452, using: .udp)
        defer { connection.cancel() }
        let states = AsyncStream<NWConnection.State> { stream in
            connection.stateUpdateHandler = { stream.yield($0) }
            connection.start(queue: .main)
        }
        for await state in states {
            if case .ready = state { return }
            if case .waiting = state {
                status = "Waiting for your local network. Click Allow if macOS asks. You can also turn it on in "
                    + "System Settings > Privacy & Security > Local Network."
            }
        }
    }

    // MARK: Running the script

    /// Python, 7-Zip and the script, unpacked next to the game.
    func unpackTools() throws -> URL {
        let files = FileManager.default, tools = home.appending(path: "launcher-\(version)")
        if !files.fileExists(atPath: tools.path) {
            try files.createDirectory(at: home, withIntermediateDirectories: true)
            for old in try files.contentsOfDirectory(at: home, includingPropertiesForKeys: nil)
            where old.lastPathComponent.hasPrefix("launcher-") && old.hasDirectoryPath {
                try files.removeItem(at: old)
            }
            let new = home.appending(path: "launcher-new")
            try files.createDirectory(at: new, withIntermediateDirectories: true)
            try execute("/usr/bin/tar", "-xzf", Bundle.main.path(forResource: "tools", ofType: "tgz") ?? "",
                        "-C", new.path)
            try clearDownloadMark(new)
            try files.moveItem(at: new, to: tools)
        }
        return tools
    }

    func execute(_ command: String, _ arguments: String...) throws {
        let process = try Process.run(URL(filePath: command), arguments: arguments)
        process.waitUntilExit()
        if process.terminationStatus != 0 { throw CocoaError(.executableLoad) }
    }

    func run(_ arguments: [String]) {
        stopInstalling()
        tryAgain = { [weak self] in self?.run(arguments) }
        (problem, progress, status, output) = (nil, nil, "Getting ready", "")
        do {
            let tools = try unpackTools()
            let process = Process(), pipe = Pipe()
            process.executableURL = tools.appending(path: "bin/python3")
            process.arguments = ["-I", "-B", "-u", tools.appending(path: "bar").path] + arguments
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = pipe
            process.standardError = pipe
            try process.run()
            script = process
            Thread.detachNewThread {
                while case let data = pipe.fileHandleForReading.availableData, !data.isEmpty {
                    DispatchQueue.main.async { self.show(String(decoding: data, as: UTF8.self), from: process) }
                }
                process.waitUntilExit()
                DispatchQueue.main.async { self.finished(process) }
            }
        } catch {
            problem = "Could not set up the launcher: \(error.localizedDescription)"
        }
    }

    /// Stops a download, which continues the next time. A running game stays open.
    func stopInstalling() {
        guard let running = script, running.isRunning, game == nil else { return }
        script = nil
        running.interrupt()
        running.waitUntilExit()
    }

    /// The script prints one line per step, and curl, 7-Zip and BAR's downloader print percentages.
    func show(_ text: String, from process: Process) {
        guard process === script else { return }
        output += text
        let ends: [Character] = ["\n", "\r", "\r\n", "\u{8}"]  // the percentages overwrite each other
        while let end = output.firstIndex(where: ends.contains) {
            let line = output[..<end].trimmingCharacters(in: .whitespaces)
            output = String(output[output.index(after: end)...])
            if let percent = line.firstMatch(of: #/(\d+(?:\.\d+)?)%/#) {
                progress = (Double(percent.1) ?? 0) / 100
            } else if line.first?.isUppercase == true {  // the tools' own chatter starts differently
                (status, progress) = (line, nil)
            }
        }
    }

    func finished(_ process: Process) {
        guard process === script else { return }
        script = nil
        if process.terminationStatus == 0 { return NSApp.terminate(nil) }
        problem = status
        setVisible(true)
    }

    // MARK: Window

    var game: NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { $0.executableURL?.lastPathComponent == "spring" }
    }

    func setVisible(_ visible: Bool) {
        NSApp.setActivationPolicy(visible ? .regular : .accessory)
        guard visible else { return window.orderOut(nil) }
        if !window.isVisible { window.center() }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { game?.activate() }
        return true
    }

    func windowWillClose(_: Notification) {
        NSApp.terminate(nil)
    }

    func applicationWillTerminate(_: Notification) {
        stopInstalling()
    }

    func showLogs() {
        let log = home.appending(path: "infolog.txt")
        NSWorkspace.shared.activateFileViewerSelecting([FileManager.default.fileExists(atPath: log.path) ? log : home])
    }
}

struct LauncherView: View {
    @ObservedObject var launcher: Launcher

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 88, height: 88)
            Text("Beyond All Reason").font(.title2.bold())
            if let problem = launcher.problem {
                Text(problem).multilineTextAlignment(.center).textSelection(.enabled)
                HStack {
                    Button("Show log files", action: launcher.showLogs)
                    Button("Try again") { launcher.tryAgain() }.keyboardShortcut(.defaultAction)
                }
            } else if let match = launcher.match {
                Text("LAN match on \(match.map). Who are you?")
                ForEach(match.friends, id: \.self) { name in
                    Button { launcher.join(as: name) } label: { Text(name).frame(width: 220) }
                }
            } else {
                ProgressView(value: launcher.progress).progressViewStyle(.linear)
                HStack(alignment: .top) {
                    Text(launcher.status)
                    Spacer()
                    if let progress = launcher.progress {
                        Text(progress, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                    }
                }
                .font(.callout).foregroundStyle(.secondary)
            }
        }
        .controlSize(.large)
        .fixedSize(horizontal: false, vertical: true)
        .padding(28)
        .frame(width: 440)
    }
}

@main
enum Main {
    @MainActor static let launcher = Launcher()

    @MainActor static func main() {
        let app = NSApplication.shared, menu = NSMenu()
        menu.addItem(withTitle: "Quit Beyond All Reason", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        app.mainMenu = NSMenu()
        app.mainMenu?.addItem(NSMenuItem())
        app.mainMenu?.items[0].submenu = menu
        app.delegate = launcher
        app.run()
    }
}
