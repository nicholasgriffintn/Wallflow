import Foundation

enum NASA {
    private typealias Object = [String: Any]

    static func refresh(load: (URL) async throws -> Any = OnlineSources.json,
                        download: (RemoteWallpaper) async throws -> Void) async throws {
        let apod = URL(string: "https://api.nasa.gov/planetary/apod?api_key=DEMO_KEY&count=5")!
        let topic = ["nebula", "galaxy", "supernova", "star cluster"].randomElement()!
        var library = URLComponents(string: "https://images-api.nasa.gov/search")!
        library.queryItems = [URLQueryItem(name: "q", value: topic), URLQueryItem(name: "media_type", value: "image")]

        // Only contact the keyless library if APOD yields no usable wallpaper.
        var failures: [String] = []
        for (name, url) in [("APOD", apod), ("Image Library", library.url!)] {
            do {
                try Task.checkCancellation()
                let response = try await load(url)
                let images = url == apod ? apodImages(response) : libraryImages(response).shuffled()
                var saved = 0
                var problem = "No usable images"
                for image in images.prefix(8) {
                    try Task.checkCancellation()
                    do {
                        try await download(image)
                        saved += 1
                        if saved == 4 { break }
                    } catch {
                        problem = error.localizedDescription
                    }
                }
                if saved > 0 { return }
                failures.append("\(name): \(problem)")
            } catch {
                try Task.checkCancellation()
                failures.append("\(name): \(error.localizedDescription)")
            }
        }
        throw NSError(domain: "Wallflow", code: 3, userInfo: [
            NSLocalizedDescriptionKey: failures.joined(separator: " · ")
        ])
    }

    private static func imageURL(_ value: Any?) -> URL? {
        guard let path = value as? String, let url = URL(string: path),
              url.scheme == "https", url.host != nil,
              ["jpg", "jpeg", "png", "webp"].contains(url.pathExtension.lowercased()) else { return nil }
        return url
    }

    private static func apodImages(_ response: Any) -> [RemoteWallpaper] {
        let items = response as? [Object] ?? (response as? Object).map { [$0] } ?? []
        return items.compactMap { item in
            guard item["media_type"] as? String == "image",
                  let url = imageURL(item["hdurl"]) ?? imageURL(item["url"]) else { return nil }
            let date = (item["date"] as? String ?? "").filter(\.isNumber)
            let page = date.count == 8 ? "ap\(date.suffix(6)).html" : "astropix.html"
            let credit = ["NASA APOD", item["title"] as? String, item["copyright"] as? String]
                .compactMap { $0 }.joined(separator: " · ")
            return RemoteWallpaper(url: url, source: "NASA", credit: credit,
                                   page: URL(string: "https://apod.nasa.gov/apod/\(page)"))
        }
    }

    private static func libraryImages(_ response: Any) -> [RemoteWallpaper] {
        guard let collection = (response as? Object)?["collection"] as? Object,
              let items = collection["items"] as? [Object] else { return [] }
        return items.compactMap { item in
            guard let data = (item["data"] as? [Object])?.first,
                  data["media_type"] as? String == "image",
                  let id = data["nasa_id"] as? String,
                  let links = item["links"] as? [Object] else { return nil }
            let candidates = links.compactMap { link -> (url: URL, width: Int)? in
                guard link["render"] as? String == "image", link["rel"] as? String != "preview",
                      let url = imageURL(link["href"]), url.host == "images-assets.nasa.gov",
                      let width = link["width"] as? Int, width >= 1920,
                      let height = link["height"] as? Int, height >= 900,
                      (link["size"] as? Int ?? 0) <= OnlineSources.maxImageBytes else { return nil }
                return (url, width)
            }
            guard let best = candidates.max(by: { $0.width < $1.width }) else { return nil }
            let credit = ["NASA", data["title"] as? String, data["secondary_creator"] as? String]
                .compactMap { $0 }.joined(separator: " · ")
            return RemoteWallpaper(url: best.url, source: "NASA", credit: credit,
                                   page: URL(string: "https://images.nasa.gov/details/")!.appendingPathComponent(id))
        }
    }
}
