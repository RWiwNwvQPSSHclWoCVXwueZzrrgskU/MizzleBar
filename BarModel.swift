import AppKit
import ServiceManagement
import SwiftUI

/// What one line of the list shows.
struct AppRow: Identifiable {
    let app: ListedApp
    var copy: InstalledCopy?
    var icon: NSImage?
    var isRunning = false
    var isWaiting = false          // asked to quit, and still open: it probably has a question for you
    var openedFrom: String?        // the folder, when the copy that is open isn't the installed one
    var openVersion: String?
    var standing = Standing.unknown
    var id: String { app.id }
}

@MainActor
final class BarModel: ObservableObject {
    static let shared = BarModel()

    @Published private(set) var rows: [AppRow] = []
    @Published private(set) var isChecking = false
    @Published private(set) var checkedAt: Date?
    @Published private(set) var problem: String?
    @Published private(set) var newerSelf: String?
    @Published private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled
    @Published private(set) var favourites: Set<String>
    @Published var checksByItself: Bool {
        didSet {
            store.set(checksByItself, forKey: "checksByItself")
            if checksByItself { checkIfDue() }
        }
    }

    let ownVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    private let store = UserDefaults.standard
    private var latest: [String: String]             // GitHub's versions, by bundle ID
    private var askedToQuit: [String: Date] = [:]
    private var watcher: NSKeyValueObservation?
    private static let folders = [URL(fileURLWithPath: "/Applications"),
                                  FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")]

    private init() {
        favourites = ListedApp.carriedOver(store.stringArray(forKey: "favourites") ?? [])
        checksByItself = store.object(forKey: "checksByItself") as? Bool ?? true
        latest = store.dictionary(forKey: "latest") as? [String: String] ?? [:]
        checkedAt = store.object(forKey: "checkedAt") as? Date
        // This list has every app in it, including those that live only in the menu bar.
        watcher = NSWorkspace.shared.observe(\.runningApplications) { _, _ in
            Task { @MainActor in BarModel.shared.refresh() }
        }
        refresh()
    }

    /// Mizzle Bar has just been opened from the menu bar.
    func appeared() {
        problem = nil
        opensAtLogin = SMAppService.mainApp.status == .enabled
        refresh()
        checkIfDue()
    }

    // MARK: What is installed and open

    private func running(_ app: ListedApp) -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).filter { !$0.isTerminated }
    }

    private func installedCopy(_ app: ListedApp) -> InstalledCopy? {
        if let copy = InstalledCopy.find(app, in: BarModel.folders) { return copy }
        // Not in Applications, so take the one macOS knows about, unless it has been thrown away.
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID),
              !url.path.contains("/.Trash") else { return nil }
        return InstalledCopy.read(url, bundleID: app.bundleID)
    }

    func refresh() {
        let old = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
        rows = ListedApp.all.map { app in
            var row = AppRow(app: app)
            row.copy = installedCopy(app)
            if let before = old[app.id], before.copy == row.copy, let icon = before.icon {
                row.icon = icon
            } else if let copy = row.copy {
                row.icon = NSWorkspace.shared.icon(forFile: copy.url.path)
            }
            let open = running(app)
            row.isRunning = !open.isEmpty
            // After a minute, take it that you answered its question with "keep it open".
            if open.isEmpty || askedToQuit[app.id].map({ Date().timeIntervalSince($0) > 60 }) == true { askedToQuit[app.id] = nil }
            row.isWaiting = askedToQuit[app.id].map { Date().timeIntervalSince($0) > 2.5 } ?? false
            if let url = open.first?.bundleURL,
               url.resolvingSymlinksInPath().path != row.copy?.url.resolvingSymlinksInPath().path {
                row.openedFrom = url.deletingLastPathComponent().lastPathComponent
                row.openVersion = InstalledCopy.read(url, bundleID: app.bundleID)?.version
            }
            row.standing = Standing.of(installed: row.copy?.version, onGitHub: latest[app.id])
            return row
        }
        if case .behind(let version) = Standing.of(installed: ownVersion, onGitHub: latest[ListedApp.itself.id]) {
            newerSelf = version
        } else {
            newerSelf = nil
        }
    }

    // MARK: Opening and closing

    /// Opens the app, or brings it to the front.
    func open(_ row: AppRow, inFront: Bool = true) {
        guard let url = running(row.app).first?.bundleURL ?? row.copy?.url else {
            showReleases(row.app)
            return
        }
        askedToQuit[row.id] = nil
        let how = NSWorkspace.OpenConfiguration()
        how.activates = inFront
        let name = row.app.name
        NSWorkspace.shared.openApplication(at: url, configuration: how) { _, error in
            guard let reason = error?.localizedDescription else { return }
            Task { @MainActor in BarModel.shared.problem = "\(name) couldn't be opened. \(reason)" }
        }
    }

    /// Asks the app to quit, the same as Command-Q. It is never forced, so it can still ask you to save, or to wait.
    func close(_ row: AppRow) {
        let open = running(row.app)
        guard !open.isEmpty else { return }
        askedToQuit[row.id] = Date()
        for one in open { one.terminate() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            Task { @MainActor in BarModel.shared.stillOpen(row.app) }
        }
    }

    /// It has been asked to quit and hasn't, so it may be showing a question. Bring that to the front.
    private func stillOpen(_ app: ListedApp) {
        refresh()
        guard askedToQuit[app.id] != nil, let one = running(app).first else { return }
        one.activate(options: [])
    }

    var closedFavourites: [AppRow] { rows.filter { favourites.contains($0.id) && $0.copy != nil && !$0.isRunning } }
    var closed: [AppRow] { rows.filter { $0.copy != nil && !$0.isRunning } }
    var opened: [AppRow] { rows.filter { $0.isRunning } }

    func openFavourites() { for row in closedFavourites { open(row, inFront: false) } }
    func openAll() { for row in closed { open(row, inFront: false) } }
    func closeAll() { for row in opened { close(row) } }

    func toggleFavourite(_ row: AppRow) {
        if favourites.remove(row.id) == nil { favourites.insert(row.id) }
        store.set(favourites.sorted(), forKey: "favourites")
    }

    // MARK: GitHub

    func showReleases(_ app: ListedApp) { NSWorkspace.shared.open(app.releasesPage) }

    /// At most every six hours, when the list is opened.
    private func checkIfDue() {
        guard checksByItself else { return }
        if let last = checkedAt, last <= Date(), Date().timeIntervalSince(last) < 6 * 3600 { return }
        check(quietly: true)
    }

    func checkNow() { check(quietly: false) }

    private func check(quietly: Bool) {
        guard !isChecking else { return }
        isChecking = true
        if !quietly { problem = nil }
        Task { @MainActor in
            let session = URLSession(configuration: .ephemeral)      // keeps no cookies and no history
            let answers = await BarModel.ask(ListedApp.all + [ListedApp.itself], session)
            session.finishTasksAndInvalidate()
            var failed = 0
            for (id, answer) in answers {
                switch answer {
                case .version(let version): latest[id] = version
                case .noRelease: latest[id] = nil
                case .failed: failed += 1
                }
            }
            store.set(latest, forKey: "latest")
            if failed == 0 {
                checkedAt = Date()
                store.set(checkedAt, forKey: "checkedAt")
            } else if !quietly {
                problem = failed == answers.count ? "GitHub couldn't be reached. Are you online?"
                    : "GitHub didn't answer for \(failed) of the apps. Try again in a minute."
            }
            isChecking = false
            refresh()
        }
    }

    private nonisolated static func ask(_ apps: [ListedApp], _ session: URLSession) async -> [String: GitHub.Answer] {
        await withTaskGroup(of: (String, GitHub.Answer).self) { group in
            for app in apps { group.addTask { (app.id, await GitHub.latest(app, using: session)) } }
            var answers: [String: GitHub.Answer] = [:]
            for await (id, answer) in group { answers[id] = answer }
            return answers
        }
    }

    // MARK: Login

    func setOpensAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            problem = "That couldn't be changed. Make sure Mizzle Bar is in your Applications folder."
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
        if on && SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}
