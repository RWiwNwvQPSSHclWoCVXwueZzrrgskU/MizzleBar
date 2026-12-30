import Foundation

/// One of the apps Mizzle Bar looks after. To add another, add a line to `all`.
struct ListedApp: Identifiable, Hashable {
    let name: String
    let bundleID: String     // how macOS knows it, whatever the file is called
    let repo: String         // its name on GitHub

    var id: String { bundleID }
    var releasesPage: URL { URL(string: "https://github.com/\(ListedApp.owner)/\(repo)/releases/latest")! }

    static let owner = "RWiwNwvQPSSHclWoCVXwueZzrrgskU"
    static let all = [
        ListedApp(name: "Copy Done", bundleID: "local.copydone", repo: "CopyDone"),
        ListedApp(name: "External Check", bundleID: "local.externalcheck", repo: "ExternalCheck"),
        ListedApp(name: "Ice", bundleID: "local.private.twinlock", repo: "Ice"),
        ListedApp(name: "Minder", bundleID: "local.holdfast.app", repo: "Minder"),
        ListedApp(name: "Mizzle Audio", bundleID: "com.example.MizzleAudio", repo: "MizzleAudio"),
        ListedApp(name: "Mizzle Librarian", bundleID: "local.mizzle-librarian", repo: "MizzleLibrarian"),
        ListedApp(name: "Mizzle Vault", bundleID: "com.example.Mizzle", repo: "MizzleVault"),
        ListedApp(name: "Mizzle Video", bundleID: "com.example.MizzleVideo", repo: "MizzleVideo"),
        ListedApp(name: "Nightwatch", bundleID: "com.example.SkyWatch", repo: "Nightwatch"),
        ListedApp(name: "Spacebar", bundleID: "local.diskspace.app", repo: "Spacebar"),
        ListedApp(name: "Ticker Bar", bundleID: "local.tickerbar", repo: "TickerBar"),
        ListedApp(name: "USB Activity", bundleID: "local.usbactivity", repo: "USBActivity"),
    ]
    /// Apps that became another one, so that a star given to the old one carries over.
    static let became = ["local.name-fixer": "local.mizzle-librarian"]
    static func carriedOver(_ stars: [String]) -> Set<String> { Set(stars.map { became[$0] ?? $0 }) }

    /// Mizzle Bar itself, so that it can say when there is a newer one.
    static let itself = ListedApp(name: "Mizzle Bar", bundleID: "local.mizzlebar", repo: "MizzleBar")
}

/// A version number such as 1.7.4, compared part by part, so 1.10 is newer than 1.9 and 1.4.0 is the same as 1.4.
struct Version: Comparable {
    let text: String
    private let parts: [Int]

    /// Takes "1.7.4" or "v1.7.4". Nil for anything that isn't numbers and dots.
    init?(_ text: String) {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.lowercased().hasPrefix("v") { text.removeFirst() }
        let pieces = text.split(separator: ".", omittingEmptySubsequences: false)
        var numbers: [Int] = []
        for piece in pieces {
            guard !piece.isEmpty, piece.allSatisfy({ $0.isASCII && $0.isNumber }), let n = Int(piece) else { return nil }
            numbers.append(n)
        }
        while numbers.count > 1 && numbers.last == 0 { numbers.removeLast() }
        self.text = text
        parts = numbers
    }

    static func == (a: Version, b: Version) -> Bool { a.parts == b.parts }
    static func < (a: Version, b: Version) -> Bool { a.parts.lexicographicallyPrecedes(b.parts) }
}

/// How the copy on this Mac compares with the one on GitHub.
enum Standing: Equatable {
    case latest
    case behind(String)      // the newer version on GitHub
    case ahead(String)       // built here and not released yet; GitHub's version
    case unknown

    static func of(installed: String?, onGitHub: String?) -> Standing {
        guard let mine = installed.flatMap(Version.init), let theirs = onGitHub.flatMap(Version.init) else { return .unknown }
        if mine == theirs { return .latest }
        return mine < theirs ? .behind(theirs.text) : .ahead(theirs.text)
    }
}

/// A copy of an app on this Mac.
struct InstalledCopy: Equatable {
    let url: URL
    let version: String

    /// Reads the app's own details each time. macOS remembers old answers, which are wrong just after an update.
    static func read(_ url: URL, bundleID: String) -> InstalledCopy? {
        guard let data = try? Data(contentsOf: url.appendingPathComponent("Contents/Info.plist")),
              let info = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any],
              info["CFBundleIdentifier"] as? String == bundleID else { return nil }
        return InstalledCopy(url: url, version: info["CFBundleShortVersionString"] as? String ?? "")
    }

    /// The copy in the first of these folders that has one: by its usual name, or else under any other.
    static func find(_ app: ListedApp, in folders: [URL]) -> InstalledCopy? {
        for folder in folders {
            if let copy = read(folder.appendingPathComponent(app.name + ".app"), bundleID: app.bundleID) { return copy }
        }
        for folder in folders {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
            let copies = names.filter { $0.hasSuffix(".app") }.sorted()
                .compactMap { read(folder.appendingPathComponent($0), bundleID: app.bundleID) }
            if let newest = copies.max(by: { (Version($0.version) ?? Version("0")!) < (Version($1.version) ?? Version("0")!) }) { return newest }
        }
        return nil
    }
}

/// Asks GitHub which version is the latest. It opens the same "latest release" address as a browser would, and GitHub
/// answers by moving on to that release's own page, whose address ends in the version. Nothing about you is sent.
enum GitHub {
    enum Answer: Equatable {
        case version(String)
        case noRelease
        case failed
    }

    static func version(fromPage url: URL) -> String? {
        guard url.scheme == "https", url.host == "github.com" else { return nil }
        let parts = url.pathComponents
        guard parts.count == 6, parts[3] == "releases", parts[4] == "tag" else { return nil }
        return Version(parts[5])?.text
    }

    static func latest(_ app: ListedApp, using session: URLSession) async -> Answer {
        var request = URLRequest(url: app.releasesPage, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.httpMethod = "HEAD"
        guard let (_, response) = try? await session.data(for: request),
              let page = response as? HTTPURLResponse else { return .failed }
        if page.statusCode == 404 { return .noRelease }
        guard page.statusCode == 200, let url = page.url else { return .failed }
        // With no release yet, GitHub shows the list of releases instead.
        return version(fromPage: url).map { .version($0) } ?? .noRelease
    }
}
