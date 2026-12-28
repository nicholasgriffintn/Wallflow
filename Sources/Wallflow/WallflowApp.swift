import SwiftUI
import AppKit
import ServiceManagement

@main
struct WallflowApp: App {
    @StateObject private var manager = WallpaperManager()

    var body: some Scene {
        MenuBarExtra("Wallflow", systemImage: "photo.on.rectangle.angled") {
            WallflowMenu(manager: manager)
        }
        .menuBarExtraStyle(.window)
    }
}

struct WallflowMenu: View {
    @ObservedObject var manager: WallpaperManager

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "photo.on.rectangle.angled").font(.title2)
                VStack(alignment: .leading) {
                    Text("Wallflow").font(.headline)
                    Text(manager.status).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer()
            }
            if let url = manager.currentURL, let image = NSImage(contentsOf: url) {
                Image(nsImage: image).resizable().scaledToFill()
                    .frame(width: 310, height: 130).clipped().cornerRadius(9)
                Text(url.deletingPathExtension().lastPathComponent)
                    .font(.caption).lineLimit(1)
            }
            HStack(spacing: 8) {
                Button { manager.previous() } label: { Label("Previous", systemImage: "backward.fill") }
                Button { manager.togglePause() } label: {
                    Label(manager.paused ? "Resume" : "Pause", systemImage: manager.paused ? "play.fill" : "pause.fill")
                }
                Button { manager.next() } label: { Label("Next", systemImage: "forward.fill") }
            }
            .buttonStyle(.bordered)
            Divider()
            Picker("Change every", selection: $manager.intervalMinutes) {
                Text("5 minutes").tag(5)
                Text("15 minutes").tag(15)
                Text("30 minutes").tag(30)
                Text("1 hour").tag(60)
                Text("6 hours").tag(360)
                Text("Daily").tag(1440)
            }
            .onChange(of: manager.intervalMinutes) { _ in manager.saveSettings() }
            Toggle("Shuffle", isOn: $manager.shuffle)
                .onChange(of: manager.shuffle) { _ in manager.saveSettings() }
            Toggle("Launch at login", isOn: Binding(
                get: { manager.launchAtLogin },
                set: { manager.setLaunchAtLogin($0) }
            ))
            Divider()
            Text("Online sources").font(.headline)
            Toggle("Wallhaven", isOn: $manager.wallhavenEnabled)
                .onChange(of: manager.wallhavenEnabled) { _ in manager.sourceSettingsChanged() }
            Toggle("NASA astronomy", isOn: $manager.nasaEnabled)
                .onChange(of: manager.nasaEnabled) { _ in manager.sourceSettingsChanged() }
            Toggle("Wikimedia Commons", isOn: $manager.wikimediaEnabled)
                .onChange(of: manager.wikimediaEnabled) { _ in manager.sourceSettingsChanged() }
            Text("Categories").font(.headline)
            Text("Select one or more. NASA supplies Space only.")
                .font(.caption).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                ForEach(WallpaperCategory.all) { category in
                    Toggle(category.title, isOn: Binding(
                        get: { manager.selectedCategories.contains(category.id) },
                        set: { _ in manager.toggleCategory(category.id) }
                    ))
                }
            }
            Button(manager.fetching ? "Fetching…" : "Refresh wallpapers") {
                manager.sourceSettingsChanged()
            }.disabled(manager.fetching || manager.selectedCategories.isEmpty)
            if let credit = manager.currentCredit {
                Text(credit).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                if manager.currentPage != nil {
                    Button("View image source and licence") { manager.openCurrentSource() }
                }
            }
            Divider()
            HStack {
                Button("Add folder…") { manager.chooseFolder() }
                Button("Open wallpapers") { manager.openWallpapersFolder() }
            }
            if manager.hasCustomFolder {
                Button("Remove custom folder") { manager.removeCustomFolder() }
            }
            Toggle("Use starter wallpapers", isOn: $manager.includeStarter)
                .onChange(of: manager.includeStarter) { _ in manager.saveSettings() }
            HStack {
                Text("\(manager.wallpaperCount) wallpapers").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
            if let error = manager.lastError ?? manager.refreshError {
                Text(error).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(width: 342)
    }
}
