import CoreImage
import LumeCore
import XCTest

final class RenderTests: XCTestCase {
    let source = CIImage(color: CIColor(red: 0.65, green: 0.35, blue: 0.25))
        .cropped(to: CGRect(x: 0, y: 0, width: 128, height: 96))

    func testAllLooksRender() throws {
        for item in Look.all {
            var edit = Recipe()
            edit.look = item.name
            let result = StudioEngine.render(source, edit, faces: [])
            XCTAssertEqual(try StudioEngine.frame(result).width, 128, item.name)
        }
    }

    func testCropAndRotate() throws {
        var edit = Recipe()
        edit.turns = 1
        edit.mirror = true
        let rotated = try StudioEngine.frame(StudioEngine.render(source, edit, faces: []))
        XCTAssertEqual(rotated.width, 96)
        XCTAssertEqual(rotated.height, 128)
        edit.aspect = 1
        let square = try StudioEngine.frame(StudioEngine.render(source, edit, faces: []))
        XCTAssertEqual(square.width, 96)
        XCTAssertEqual(square.height, 96)
    }

    func testNoFaceAndLocalizedFilters() throws {
        XCTAssertTrue(try Portrait.find(source).isEmpty)
        let sample = Portrait(
            box: CGRect(x: 0.2, y: 0.1, width: 0.6, height: 0.8),
            left: CGRect(x: 0.3, y: 0.55, width: 0.1, height: 0.06),
            right: CGRect(x: 0.6, y: 0.55, width: 0.1, height: 0.06),
            mouth: CGRect(x: 0.4, y: 0.24, width: 0.2, height: 0.1),
            inner: CGRect(x: 0.42, y: 0.26, width: 0.16, height: 0.05),
            nose: CGRect(x: 0.46, y: 0.4, width: 0.08, height: 0.1))
        for tool in Tool.faceTools {
            var edit = Recipe()
            edit.set(tool, 60)
            let result = StudioEngine.render(source, edit, faces: [sample])
            XCTAssertEqual(try StudioEngine.frame(result).height, 96, tool.rawValue)
        }
    }
}
