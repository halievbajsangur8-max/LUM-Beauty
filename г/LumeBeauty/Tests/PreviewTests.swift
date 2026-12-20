import ImageIO
import LumeCore
import UniformTypeIdentifiers
import XCTest

final class PreviewTests: XCTestCase {
    private func sample(_ type: UTType, orientation: Int = 1) throws -> Data {
        let context = try XCTUnwrap(
            CGContext(
                data: nil, width: 120, height: 60,
                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(red: 0.4, green: 0.2, blue: 0.1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 120, height: 60))
        let image = try XCTUnwrap(context.makeImage())
        let buffer = NSMutableData()
        let writer = try XCTUnwrap(
            CGImageDestinationCreateWithData(
                buffer as CFMutableData, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(
            writer, image,
            [kCGImagePropertyOrientation: orientation] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(writer))
        return buffer as Data
    }

    func testInvalidInput() throws {
        XCTAssertThrowsError(try Preview.decode(Data()))
        XCTAssertThrowsError(try Preview.decode(Data([255, 0, 12])))
        let png = try sample(.png)
        XCTAssertThrowsError(try Preview.decode(png, limit: 0))
    }

    func testPNGSize() throws {
        let result = try Preview.decode(sample(.png), limit: 60)
        XCTAssertEqual(result.width, 60)
        XCTAssertEqual(result.height, 30)
    }

    func testJPEGOrientation() throws {
        let result = try Preview.decode(sample(.jpeg, orientation: 6), limit: 60)
        XCTAssertEqual(result.width, 30)
        XCTAssertEqual(result.height, 60)
    }

    func testHEICWhenEncoderAvailable() throws {
        let formats = CGImageDestinationCopyTypeIdentifiers() as NSArray
        try XCTSkipUnless(formats.contains(UTType.heic.identifier))
        XCTAssertEqual(try Preview.decode(sample(.heic), limit: 60).width, 60)
    }
}
