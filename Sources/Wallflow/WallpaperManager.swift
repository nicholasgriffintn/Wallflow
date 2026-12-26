import AppKit
import Foundation
import ServiceManagement

@MainActor
final class WallpaperManager: ObservableObject {
    @Published var intervalMinutes: Int = 30
    @Published var shuffle = true
    @Published var paused = false
    @Published var includeStarter = true
    @Published private(set) var currentURL: URL?
    @Published private(set) var wallpaperCount = 0
    @Published private(set) var lastError: String?
    @Published private(set) var launchAtLogin = false
    @Published private(set) var hasCustomFolder = false

    private let defaults = UserDefaults.standard
    private let fm = FileManager.default
    private var timer: Timer?
    private var files: [URL] = []
    private var history: [URL] = []
    private var historyPosition = -1
    private var shuffleQueue: [URL] = []
    private var customFolder: URL?
    private var lastRotation = Date()

    var status: String {
        if wallpaperCount == 0 { return "Add a folder or enable starter wallpapers" }
        return paused ? "Paused" : "Rotates every \(intervalMinutes) min"
    }

    init() {
        let savedInterval = defaults.integer(forKey: "intervalMinutes")
        intervalMinutes = [5,15,30,60,360,1440].contains(savedInterval) ? savedInterval : 30
        shuffle = defaults.object(forKey: "shuffle") as? Bool ?? true
        paused = defaults.bool(forKey: "paused")
        includeStarter = defaults.object(forKey: "includeStarter") as? Bool ?? true
        launchAtLogin = SMAppService.mainApp.status == .enabled
        restoreFolder()
        reload()
        schedule()
    }

    private var starterFolder: URL? {
        Bundle.main.resourceURL?.appendingPathComponent("Wallpapers", isDirectory: true)
    }

    private var supportedExtensions: Set<String> { ["jpg", "jpeg", "png", "heic", "tif", "tiff", "webp"] }

    private func images(in folder: URL) -> [URL] {
        guard let enumerator = fm.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey],
                                             options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        return enumerator.compactMap { $0 as? URL }.filter {
            supportedExtensions.contains($0.pathExtension.lowercased()) &&
            ((try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true)
        }
    }

    func reload() {
        var candidates: [URL] = []
        if includeStarter, let folder = starterFolder { candidates += images(in: folder) }
        if let folder = customFolder { candidates += images(in: folder) }
        let updated = Array(Set(candidates)).sorted { $0.path < $1.path }
        if updated != files { shuffleQueue.removeAll() }
        files = updated
        wallpaperCount = files.count
        if let currentURL, !files.contains(currentURL) { self.currentURL = nil }
    }

    func saveSettings() {
        defaults.set(intervalMinutes, forKey: "intervalMinutes")
        defaults.set(shuffle, forKey: "shuffle")
        defaults.set(paused, forKey: "paused")
        defaults.set(includeStarter, forKey: "includeStarter")
        reload()
        schedule()
    }

    private func schedule() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.paused else { return }
                if Date().timeIntervalSince(self.lastRotation) >= Double(self.intervalMinutes * 60) {
                    self.next()
                }
            }
        }
        timer?.tolerance = 2
    }

    func togglePause() {
        paused.toggle()
        lastRotation = Date()
        saveSettings()
    }

    private func pickNext() -> URL? {
        guard !files.isEmpty else { return nil }
        if shuffle {
            if shuffleQueue.isEmpty {
                shuffleQueue = files.shuffled()
                if shuffleQueue.count > 1, shuffleQueue.last == currentURL {
                    shuffleQueue.swapAt(shuffleQueue.count - 1, 0)
                }
            }
            return shuffleQueue.popLast()
        }
        guard let currentURL, let index = files.firstIndex(of: currentURL) else { return files[0] }
        return files[(index + 1) % files.count]
    }

    func next() {
        reloadIfNeeded()
        if historyPosition >= 0 && historyPosition < history.count - 1 {
            historyPosition += 1
            apply(history[historyPosition])
            return
        }
        guard let url = pickNext() else {
            lastError = "No wallpapers found. Add images to a folder."
            return
        }
        if history.count >= 100 { history.removeFirst(); historyPosition -= 1 }
        history.append(url)
        historyPosition = history.count - 1
        apply(url)
    }

    func previous() {
        guard historyPosition > 0 else { return }
        historyPosition -= 1
        apply(history[historyPosition])
    }

    private func reloadIfNeeded() {
        // Refresh to detect new images added while app is running.
        let old = Set(files)
        reload()
        if Set(files) != old { shuffleQueue.removeAll() }
    }

    private func apply(_ url: URL) {
        guard fm.fileExists(atPath: url.path) else {
            lastError = "Image missing: \(url.lastPathComponent)"
            reload()
            return
        }
        do {
            for screen in NSScreen.screens {
                let options = NSWorkspace.shared.desktopImageOptions(for: screen) ?? [:]
                try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: options)
            }
            currentURL = url
            lastError = nil
            lastRotation = Date()
        } catch {
            lastError = "Could not change wallpaper: \(error.localizedDescription)"
        }
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Use Folder"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        setCustomFolder(url)
    }

    private func setCustomFolder(_ url: URL) {
        customFolder?.stopAccessingSecurityScopedResource()
        customFolder = url
        _ = url.startAccessingSecurityScopedResource()
        if let bookmark = try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil) {
            defaults.set(bookmark, forKey: "folderBookmark")
        } else {
            defaults.set(url.path, forKey: "folderPath")
        }
        hasCustomFolder = true
        reload()
    }

    private func restoreFolder() {
        if let data = defaults.data(forKey: "folderBookmark") {
            var stale = false
            if let url = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &stale) {
                customFolder = url
                _ = url.startAccessingSecurityScopedResource()
                hasCustomFolder = true
                if stale { setCustomFolder(url) }
                return
            }
        }
        if let path = defaults.string(forKey: "folderPath"), fm.fileExists(atPath: path) {
            customFolder = URL(fileURLWithPath: path)
            hasCustomFolder = true
        }
    }

    func removeCustomFolder() {
        customFolder?.stopAccessingSecurityScopedResource()
        customFolder = nil
        hasCustomFolder = false
        defaults.removeObject(forKey: "folderBookmark")
        defaults.removeObject(forKey: "folderPath")
        reload()
    }

    func openWallpapersFolder() {
        if let customFolder { NSWorkspace.shared.open(customFolder) }
        else if let starterFolder { NSWorkspace.shared.open(starterFolder) }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            launchAtLogin = SMAppService.mainApp.status == .enabled
            lastError = nil
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            lastError = "Login item: \(error.localizedDescription). Install app in Applications first."
        }
    }
}
