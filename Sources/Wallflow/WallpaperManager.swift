import AppKit
import Foundation
import ServiceManagement

@MainActor
final class WallpaperManager: ObservableObject {
    @Published var intervalMinutes: Int = 30
    @Published var shuffle = true
    @Published var paused = false
    @Published var includeStarter = false
    @Published var wallhavenEnabled = true
    @Published var nasaEnabled = true
    @Published var wikimediaEnabled = true
    @Published var selectedCategories: Set<String> = ["nature", "space"]
    @Published private(set) var fetching = false
    @Published private(set) var currentCredit: String?
    @Published private(set) var currentPage: URL?
    private var credits: [String: (String, URL?)] = [:]
    private var fetchTask: Task<Void, Never>?
    private var lastFetch = Date.distantPast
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
        if wallpaperCount == 0 { return fetching ? "Fetching online wallpapers…" : "Refresh sources or add a folder" }
        return paused ? "Paused" : "Rotates every \(intervalMinutes) min"
    }

    init() {
        let savedInterval = defaults.integer(forKey: "intervalMinutes")
        intervalMinutes = [5,15,30,60,360,1440].contains(savedInterval) ? savedInterval : 30
        shuffle = defaults.object(forKey: "shuffle") as? Bool ?? true
        paused = defaults.bool(forKey: "paused")
        includeStarter = defaults.object(forKey: "includeStarter") as? Bool ?? false
        wallhavenEnabled = defaults.object(forKey: "wallhavenEnabled") as? Bool ?? true
        nasaEnabled = defaults.object(forKey: "nasaEnabled") as? Bool ?? true
        wikimediaEnabled = defaults.object(forKey: "wikimediaEnabled") as? Bool ?? true
        let savedCategories = defaults.stringArray(forKey: "selectedCategories")
        selectedCategories = savedCategories.map { Set($0).intersection(Set(WallpaperCategory.all.map(\.id))) } ?? ["nature", "space"]
        launchAtLogin = SMAppService.mainApp.status == .enabled
        restoreFolder()
        reload()
        schedule()
        Task { await refreshOnline() }
    }

    private var cacheFolder: URL {
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Wallflow/Downloaded", isDirectory: true)
    }

    func refreshOnline() async {
        guard !fetching else { return }
        fetching = true
        defer { fetching = false }
        do { try fm.createDirectory(at: cacheFolder, withIntermediateDirectories: true) }
        catch { lastError = "Cache directory: \(error.localizedDescription)"; return }
        let enabled = [("Wallhaven", wallhavenEnabled), ("NASA", nasaEnabled), ("Wikimedia", wikimediaEnabled)]
        var failures: [String] = []
        let categories = WallpaperCategory.all.filter { selectedCategories.contains($0.id) }
        for (source, active) in enabled where active {
            let applicable = source == "NASA" ? categories.filter(\.supportsNASA) : categories
            for category in applicable {
                do {
                    let results = try await OnlineSources.fetch(source, query: category.search)
                    for image in results.prefix(4) {
                        do { try await download(image) }
                        catch { failures.append("\(source): \(error.localizedDescription)") }
                    }
                } catch { failures.append("\(source): \(error.localizedDescription)") }
            }
        }
        lastFetch = Date()
        reload()
        if !failures.isEmpty { lastError = failures.prefix(2).joined(separator: "; ") }
    }

    private func download(_ image: RemoteWallpaper) async throws {
        let id = image.url.absoluteString.utf8.reduce(UInt64(14695981039346656037)) { ($0 ^ UInt64($1)) &* 1099511628211 }
        let ext = image.url.pathExtension.lowercased()
        let suffix = ["jpg", "jpeg", "png", "webp"].contains(ext) ? ext : "jpg"
        let destination = cacheFolder.appendingPathComponent("\(image.source)-\(String(id, radix: 16)).\(suffix)")
        if !fm.fileExists(atPath: destination.path) {
            var request = URLRequest(url: image.url)
            request.timeoutInterval = 45
            let (temporary, response) = try await URLSession.shared.download(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  (http.expectedContentLength < 0 || http.expectedContentLength <= 25_000_000),
                  let attrs = try? fm.attributesOfItem(atPath: temporary.path),
                  ((attrs[.size] as? NSNumber)?.int64Value ?? 0) <= 25_000_000,
                  NSImage(contentsOf: temporary) != nil else {
                throw NSError(domain: "Wallflow", code: 2, userInfo: [NSLocalizedDescriptionKey: "Invalid or oversized image"])
            }
            try fm.moveItem(at: temporary, to: destination)
        }
        credits[destination.path] = (image.credit, image.page)
    }

    func sourceSettingsChanged() {
        defaults.set(wallhavenEnabled, forKey: "wallhavenEnabled")
        defaults.set(nasaEnabled, forKey: "nasaEnabled")
        defaults.set(wikimediaEnabled, forKey: "wikimediaEnabled")
        defaults.set(selectedCategories.sorted(), forKey: "selectedCategories")
        reload()
        Task { await refreshOnline() }
    }

    func toggleCategory(_ id: String) {
        if selectedCategories.contains(id) { selectedCategories.remove(id) }
        else { selectedCategories.insert(id) }
        sourceSettingsChanged()
    }

    func openCurrentSource() {
        if let currentPage { NSWorkspace.shared.open(currentPage) }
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
        let enabledNames = Set([wallhavenEnabled ? "Wallhaven" : "", nasaEnabled ? "NASA" : "", wikimediaEnabled ? "Wikimedia" : ""])
        candidates += images(in: cacheFolder).filter { enabledNames.contains($0.lastPathComponent.components(separatedBy: "-").first ?? "") }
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
        if Date().timeIntervalSince(lastFetch) > 6 * 3600 && !fetching {
            Task { await refreshOnline() }
        }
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
            currentCredit = credits[url.path]?.0 ?? (url.path.contains("/Downloaded/") ? "Downloaded wallpaper · see provider" : nil)
            currentPage = credits[url.path]?.1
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
        else { NSWorkspace.shared.open(cacheFolder) }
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
