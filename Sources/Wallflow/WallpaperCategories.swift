import Foundation

struct WallpaperCategory: Identifiable, Hashable {
    let id: String
    let title: String
    let search: String
    let supportsNASA: Bool

    static let all: [WallpaperCategory] = [
        .init(id: "nature", title: "Nature", search: "nature landscape mountains forest", supportsNASA: false),
        .init(id: "space", title: "Space", search: "space galaxy nebula stars", supportsNASA: true),
        .init(id: "minimal", title: "Minimal", search: "minimalist simple clean wallpaper", supportsNASA: false),
        .init(id: "architecture", title: "Architecture", search: "architecture buildings city skyline", supportsNASA: false),
        .init(id: "dark", title: "Dark", search: "dark moody black wallpaper", supportsNASA: false),
        .init(id: "abstract", title: "Abstract", search: "abstract geometric colorful art", supportsNASA: false)
    ]
}
