import XCTest
@testable import Wallflow

final class NASATests: XCTestCase {
    private let apod: [String: Any] = [
        "date": "2014-08-06", "title": "Saturn", "media_type": "image",
        "hdurl": "https://apod.nasa.gov/apod/image/1408/PIA14946SaturnNPcassini.jpg",
        "url": "https://apod.nasa.gov/apod/image/1408/regular.jpg"
    ]
    private let library: [String: Any] = ["collection": ["items": [[
        "data": [["media_type": "image", "nasa_id": "PIA14417", "title": "Dumbbell Nebula",
                  "secondary_creator": "NASA/JPL"]],
        "links": [
            ["rel": "preview", "render": "image", "width": 640, "href": "https://images-assets.nasa.gov/image/PIA14417/PIA14417~thumb.jpg"],
            ["rel": "canonical", "render": "image", "width": 2800, "height": 1400, "size": 490000, "href": "https://images-assets.nasa.gov/image/PIA14417/PIA14417~orig.jpg"],
            ["rel": "alternate", "render": "image", "width": 4000, "height": 3000, "size": 26000000, "href": "https://images-assets.nasa.gov/image/PIA14417/huge.jpg"]
        ]
    ]]]]

    func testAPODUsesHDAndDatedPageWithoutLibraryRequest() async throws {
        var images: [RemoteWallpaper] = []
        try await NASA.refresh(load: { url in
            XCTAssertEqual(url.host, "api.nasa.gov")
            return self.apod
        }, download: { images.append($0) })
        XCTAssertEqual(images.map(\.url.lastPathComponent), ["PIA14946SaturnNPcassini.jpg"])
        XCTAssertEqual(images.first?.page?.lastPathComponent, "ap140806.html")
    }

    func testRateLimitFallsBackToFullSizeLibraryImage() async throws {
        var hosts: [String] = []
        var images: [RemoteWallpaper] = []
        try await NASA.refresh(load: { url in
            hosts.append(url.host!)
            if url.host == "api.nasa.gov" {
                let response = HTTPURLResponse(url: url, statusCode: 429, httpVersion: nil, headerFields: nil)!
                return try OnlineSources.decodeJSON(Data(), response: response)
            }
            XCTAssertFalse(url.absoluteString.contains("api_key"))
            return self.library
        }, download: { images.append($0) })
        XCTAssertEqual(hosts, ["api.nasa.gov", "images-api.nasa.gov"])
        XCTAssertEqual(images.map(\.url.lastPathComponent), ["PIA14417~orig.jpg"])
        XCTAssertEqual(images.first?.source, "NASA")
        XCTAssertEqual(images.first?.page?.absoluteString, "https://images.nasa.gov/details/PIA14417")
        XCTAssertTrue(images.first?.credit.contains("NASA/JPL") == true)
    }

    func testVideoAndEmbedOnlyBatchFallsBack() async throws {
        let invalid = [["media_type": "video", "url": "https://example.com/video.jpg"],
                       ["media_type": "image", "url": "https://www.youtube.com/embed/video"]]
        var images: [RemoteWallpaper] = []
        try await NASA.refresh(load: { url in
            if url.host == "api.nasa.gov" { return invalid }
            return self.library
        }, download: { images.append($0) })
        XCTAssertEqual(images.map(\.url.host), ["images-assets.nasa.gov"])
    }

    func testBrokenDownloadsFallBackAndInvalidHDUsesRegularImage() async throws {
        var item = apod
        item["hdurl"] = NSNull()
        var attempted: [String] = []
        try await NASA.refresh(load: { url in
            if url.host == "api.nasa.gov" { return [item] }
            return self.library
        }, download: { image in
            attempted.append(image.url.lastPathComponent)
            if image.url.host == "apod.nasa.gov" { throw URLError(.cannotDecodeContentData) }
        })
        XCTAssertEqual(attempted, ["regular.jpg", "PIA14417~orig.jpg"])
    }

    func testBrokenImageDoesNotPreventFourSuccessfulDownloads() async throws {
        var saved: [String] = []
        try await NASA.refresh(load: { url in
            XCTAssertEqual(url.host, "api.nasa.gov")
            return (1...6).map { ["media_type": "image", "url": "https://apod.nasa.gov/\($0).jpg"] }
        }, download: { image in
            if image.url.lastPathComponent == "1.jpg" { throw URLError(.badServerResponse) }
            saved.append(image.url.lastPathComponent)
        })
        XCTAssertEqual(saved, ["2.jpg", "3.jpg", "4.jpg", "5.jpg"])
    }

    func testBothSourcesUnavailableReportFailure() async {
        do {
            try await NASA.refresh(load: { url in
                if url.host == "api.nasa.gov" {
                    let response = HTTPURLResponse(url: url, statusCode: 503, httpVersion: nil, headerFields: nil)!
                    return try OnlineSources.decodeJSON(Data(), response: response)
                }
                return []
            }, download: { _ in XCTFail() })
            XCTFail("Empty responses must not be reported as success")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("APOD"))
            XCTAssertTrue(error.localizedDescription.contains("HTTP 503"))
            XCTAssertTrue(error.localizedDescription.contains("Image Library"))
        }
    }
}
