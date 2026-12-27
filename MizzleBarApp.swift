import AppKit
import SwiftUI

@main
struct MizzleBarApp: App {
    @StateObject private var model = BarModel.shared

    var body: some Scene {
        MenuBarExtra("Mizzle Bar", systemImage: "square.grid.2x2.fill") {
            BarView(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}

struct BarView: View {
    @ObservedObject var model: BarModel

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            VStack(spacing: 2) {
                ForEach(model.rows) { row in RowView(model: model, row: row) }
            }
            .padding(6)
            if let problem = model.problem {
                Text(problem).font(.caption).foregroundStyle(Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }
            Divider()
            buttons
            Divider()
            footer
        }
        .frame(width: 370)
        .onAppear { model.appeared() }
        // The list can stay in memory between openings, so look again each time it is shown.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in model.appeared() }
    }

    private var header: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Mizzle Bar").font(.headline)
                Text(status).font(.caption).foregroundStyle(Color.secondary)
            }
            Spacer()
            Button { model.checkNow() } label: { Label("Check for updates", systemImage: "arrow.clockwise") }
                .controlSize(.small)
                .disabled(model.isChecking)
                .help("Ask GitHub for the latest version of each app")
        }
        .padding(12)
    }

    private var status: String {
        if model.isChecking { return "Asking GitHub\u{2026}" }
        let behind = model.rows.filter { if case .behind = $0.standing { return true } else { return false } }.count
        if behind > 0 { return behind == 1 ? "1 app has a newer version" : "\(behind) apps have a newer version" }
        guard let date = model.checkedAt else { return "Not checked for updates yet" }
        return "Checked \(date.formatted(date: .abbreviated, time: .shortened))"
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            if !model.favourites.isEmpty {
                Button("Open Favourites") { model.openFavourites() }.disabled(model.closedFavourites.isEmpty)
            }
            Button("Open All") { model.openAll() }.disabled(model.closed.isEmpty)
            Spacer()
            Button("Close All") { model.closeAll() }.disabled(model.opened.isEmpty)
                .help("Asks each app to quit. None of them is forced.")
        }
        .padding(12)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let newer = model.newerSelf {
                Button("Mizzle Bar \(newer) is on GitHub") { model.showReleases(ListedApp.itself) }
                    .controlSize(.small)
            }
            Toggle("Check GitHub by itself", isOn: $model.checksByItself)
                .help("When you open this list, at most every 6 hours")
            Toggle("Open Mizzle Bar at login", isOn: Binding(get: { model.opensAtLogin }, set: { model.setOpensAtLogin($0) }))
            HStack {
                Text("Version \(model.ownVersion)").font(.caption).foregroundStyle(Color.secondary)
                Spacer()
                Button("Quit Mizzle Bar") { NSApp.terminate(nil) }.controlSize(.small)
            }
        }
        .font(.callout)
        .toggleStyle(.checkbox)
        .padding(12)
    }
}

struct RowView: View {
    @ObservedObject var model: BarModel
    let row: AppRow

    var body: some View {
        HStack(spacing: 8) {
            Button { model.open(row) } label: {
                HStack(spacing: 10) {
                    icon
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text(row.app.name).font(.body)
                            if row.isRunning {
                                Circle().fill(Color.green).frame(width: 7, height: 7)
                            }
                        }
                        Text(detail).font(.caption).foregroundStyle(detailColor).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(row.isRunning ? "Bring \(row.app.name) to the front" : row.copy == nil ? "Get \(row.app.name) from GitHub" : "Open \(row.app.name)")
            if case .behind(let version) = row.standing {
                Button("Get \(version)") { model.showReleases(row.app) }
                    .controlSize(.small)
                    .help("Opens the download page in your browser")
            } else if row.copy == nil && !row.isRunning {
                Button("Get") { model.showReleases(row.app) }
                    .controlSize(.small)
            }
            Button { model.toggleFavourite(row) } label: {
                Image(systemName: isFavourite ? "star.fill" : "star")
                    .foregroundStyle(isFavourite ? Color.yellow : Color.secondary)
            }
            .buttonStyle(.plain)
            .help(isFavourite ? "Leave this out of Open Favourites" : "Include this in Open Favourites")
            Button { model.close(row) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.secondary) }
                .buttonStyle(.plain)
                .help("Close \(row.app.name)")
                .opacity(row.isRunning ? 1 : 0)
                .disabled(!row.isRunning)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
    }

    private var isFavourite: Bool { model.favourites.contains(row.id) }

    private var icon: some View {
        Group {
            if let image = row.icon {
                Image(nsImage: image).resizable().scaledToFit()
            } else {
                Image(systemName: "app.dashed").font(.title2).foregroundStyle(Color.secondary)
            }
        }
        .frame(width: 28, height: 28)
        .opacity(row.copy == nil ? 0.5 : 1)
    }

    private var detail: String {
        if row.isWaiting { return "Still open. It may have a question for you." }
        if let folder = row.openedFrom {
            return "Open from \u{201C}\(folder)\u{201D}" + (row.openVersion.map { ", version \($0)" } ?? "")
        }
        guard let copy = row.copy else { return "Not on this Mac" }
        switch row.standing {
        case .latest: return "\(copy.version), the latest"
        case .behind: return "\(copy.version), and there is a newer one"
        case .ahead(let theirs): return "\(copy.version), newer than GitHub's \(theirs)"
        case .unknown: return copy.version
        }
    }

    private var detailColor: Color {
        if row.isWaiting || row.openedFrom != nil { return .orange }
        if case .behind = row.standing { return .orange }
        return .secondary
    }
}
