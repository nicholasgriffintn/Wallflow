import Foundation
import AppKit

struct RemoteWallpaper {
    let url: URL
    let source: String
    let credit: String
    let page: URL?
}

enum OnlineSources {
    static func fetch(_ source: String, query: String) async throws -> [RemoteWallpaper] {
        switch source {
        case "Wallhaven": return try await wallhaven(query)
        case "NASA": return try await nasa()
        case "Wikimedia": return try await wikimedia(query)
        default: return []
        }
    }

    private static func json(_ url: URL) async throws -> Any {
        var request = URLRequest(url: url)
        request.timeoutInterval = 25
        request.setValue("Wallflow/1.1 (personal desktop wallpaper manager)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw NSError(domain: "Wallflow", code: 1, userInfo: [NSLocalizedDescriptionKey: "Source request failed"])
        }
        return try JSONSerialization.jsonObject(with: data)
    }

    private static func wallhaven(_ query: String) async throws -> [RemoteWallpaper] {
        var c = URLComponents(string: "https://wallhaven.cc/api/v1/search")!
        c.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "categories", value: "100"),
                        URLQueryItem(name: "purity", value: "100"), URLQueryItem(name: "sorting", value: "random"),
                        URLQueryItem(name: "atleast", value: "1920x1080")]
        let root = try await json(c.url!) as? [String: Any] ?? [:]
        let items = root["data"] as? [[String: Any]] ?? []
        return items.compactMap { item in
            guard let path = item["path"] as? String, let url = URL(string: path), url.scheme == "https" else { return nil }
            let page = (item["url"] as? String).flatMap(URL.init(string:))
            return RemoteWallpaper(url: url, source: "Wallhaven", credit: "Wallhaven · \(item["id"] as? String ?? "image")", page: page)
        }
    }

    private static func nasa() async throws -> [RemoteWallpaper] {
        var c = URLComponents(string: "https://api.nasa.gov/planetary/apod")!
        c.queryItems = [URLQueryItem(name: "api_key", value: "DEMO_KEY"), URLQueryItem(name: "count", value: "5")]
        let result = try await json(c.url!)
        let items = result as? [[String: Any]] ?? (result as? [String: Any]).map { [$0] } ?? []
        return items.compactMap { item in
            guard item["media_type"] as? String == "image",
                  let path = (item["hdurl"] ?? item["url"]) as? String,
                  let url = URL(string: path), url.scheme == "https" else { return nil }
            return RemoteWallpaper(url: url, source: "NASA", credit: "NASA APOD · \(item["title"] as? String ?? "Space") · \(item["copyright"] as? String ?? "")", page: URL(string: "https://apod.nasa.gov/apod/astropix.html"))
        }
    }

    private static func wikimedia(_ query: String) async throws -> [RemoteWallpaper] {
        var c = URLComponents(string: "https://commons.wikimedia.org/w/api.php")!
        c.queryItems = [URLQueryItem(name: "action", value: "query"), URLQueryItem(name: "generator", value: "search"),
                        URLQueryItem(name: "gsrsearch", value: "filetype:bitmap \(query)"),
                        URLQueryItem(name: "gsrnamespace", value: "6"), URLQueryItem(name: "gsrlimit", value: "15"),
                        URLQueryItem(name: "prop", value: "imageinfo"), URLQueryItem(name: "iiprop", value: "url|size|extmetadata"),
                        URLQueryItem(name: "iiurlwidth", value: "2560"), URLQueryItem(name: "format", value: "json")]
        let root = try await json(c.url!) as? [String: Any] ?? [:]
        let pages = (root["query"] as? [String: Any])?["pages"] as? [String: [String: Any]] ?? [:]
        return pages.values.compactMap { page in
            guard let info = (page["imageinfo"] as? [[String: Any]])?.first,
                  let width = info["width"] as? Int, width >= 1920,
                  let height = info["height"] as? Int, height >= 900,
                  let path = (info["thumburl"] ?? info["url"]) as? String,
                  let url = URL(string: path), url.scheme == "https" else { return nil }
            let meta = info["extmetadata"] as? [String: [String: Any]] ?? [:]
            let license = meta["LicenseShortName"]?["value"] as? String ?? "See source for licence"
            let pageURL = (info["descriptionurl"] as? String).flatMap(URL.init(string:))
            return RemoteWallpaper(url: url, source: "Wikimedia", credit: "Wikimedia Commons · \(license) · \(page["title"] as? String ?? "Image")", page: pageURL)
        }
    }
}
