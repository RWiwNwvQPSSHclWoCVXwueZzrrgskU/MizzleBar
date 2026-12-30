import Foundation
var failures = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "pass" : "FAIL", what); if !ok { failures += 1 } }
func v(_ s: String) -> Version { Version(s)! }

check(v("1.10") > v("1.9"), "1.10 is newer than 1.9")
check(v("v1.7.4") == v("1.7.4"), "v1.7.4 is 1.7.4")
check(v("1.4.0") == v("1.4") && !(v("1.4") < v("1.4.0")), "1.4.0 is the same as 1.4")
check(v("1.5.1") > v("1.5"), "1.5.1 is newer than 1.5")
check(["", "v", "1.", "1..2", "beta", "1.2b", "-1"].allSatisfy { Version($0) == nil }, "anything else isn't a version")
check(Standing.of(installed: "1.7.2", onGitHub: "1.7.4") == .behind("1.7.4"), "an old copy is behind")
check(Standing.of(installed: "1.7.4", onGitHub: "1.7.4") == .latest, "the same version is the latest")
check(Standing.of(installed: "1.8", onGitHub: "1.7.4") == .ahead("1.7.4"), "one built here first is ahead")
check(Standing.of(installed: nil, onGitHub: "1.0") == .unknown && Standing.of(installed: "1.0", onGitHub: nil) == .unknown, "with one side missing it doesn't guess")

func page(_ s: String) -> String? { GitHub.version(fromPage: URL(string: s)!) }
check(page("https://github.com/someone/MizzleAudio/releases/tag/v1.7.4") == "1.7.4", "reads the version from the release's address")
check(page("https://github.com/someone/MizzleAudio/releases") == nil, "a page with no release gives none")
check(page("https://example.com/someone/MizzleAudio/releases/tag/v9") == nil, "an address that isn't GitHub's is ignored")
check(page("http://github.com/someone/MizzleAudio/releases/tag/v9") == nil, "so is one that isn't secure")

check(Set(ListedApp.all.map(\.bundleID)).count == ListedApp.all.count && Set(ListedApp.all.map(\.repo)).count == ListedApp.all.count, "no app is listed twice")
check(ListedApp.all.map(\.name) == ListedApp.all.map(\.name).sorted(), "the list is in order")

check(ListedApp.carriedOver(["local.name-fixer", "local.copydone"]) == ["local.mizzle-librarian", "local.copydone"], "a star on Name Fixer moves to Mizzle Librarian")
check(ListedApp.became.values.allSatisfy { id in ListedApp.all.contains { $0.bundleID == id } }, "and that app is on the list")

// Finding copies, in a temporary folder.
let base = FileManager.default.temporaryDirectory.appendingPathComponent("mizzlebar-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: base) }
let first = base.appendingPathComponent("first"), second = base.appendingPathComponent("second")
func make(_ folder: URL, _ file: String, _ id: String, _ version: String) {
    let contents = folder.appendingPathComponent(file + "/Contents")
    try! FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
    let info = ["CFBundleIdentifier": id, "CFBundleShortVersionString": version]
    try! PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: contents.appendingPathComponent("Info.plist"))
}
let audio = ListedApp.all.first { $0.repo == "MizzleAudio" }!
check(InstalledCopy.find(audio, in: [first, second]) == nil, "nothing installed, nothing found")
make(second, "Mizzle Audio.app", audio.bundleID, "1.7.3")
check(InstalledCopy.find(audio, in: [first, second])?.version == "1.7.3", "found in the second folder")
make(first, "Mizzle Audio.app", "someone.else", "9.0")
check(InstalledCopy.find(audio, in: [first, second])?.version == "1.7.3", "another app with the same name is passed over")
make(first, "Mizzle Audio.app", audio.bundleID, "1.7.4")
check(InstalledCopy.find(audio, in: [first, second])?.version == "1.7.4", "an update is noticed at once, and the first folder wins")
let ice = ListedApp.all.first { $0.name == "Ice" }!
make(first, "Ice 2.app", ice.bundleID, "1.5"); make(first, "Ice old.app", ice.bundleID, "1.10")
check(InstalledCopy.find(ice, in: [first])?.version == "1.10", "renamed copies are found, and the newest is used")

print(failures == 0 ? "All tests passed." : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
