#if FIS_FILM
import ARKit
import XCTest
@testable import FisAR

/// Film mode's scans (ADR-004) round-trip, and are never read as a device's world map.
final class FilmScanTests: XCTestCase {
    func testFilmScanRoundTripsAndIsNoWorldMap() throws {
        var t = matrix_identity_float4x4
        t.columns.3 = [0.1, 0.74, -1.1, 1]
        let data = try FilmScanFile(anchors: ["fis:watch-map": t]).data()
        XCTAssertEqual(FilmScanFile(data)?.transforms["fis:watch-map"], t)
        XCTAssertNil(try? NSKeyedUnarchiver.unarchivedObject(ofClass: ARWorldMap.self, from: data))
    }
}
#endif
