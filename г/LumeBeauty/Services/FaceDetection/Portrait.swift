import CoreImage
import Vision

struct Portrait {
    var box: CGRect
    var left: CGRect
    var right: CGRect
    var mouth: CGRect
    var inner: CGRect
    var nose: CGRect

    static func find(_ source: CIImage) throws -> [Portrait] {
        let scale = min(1, 960 / max(source.extent.width, source.extent.height))
        let image = source.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let request = VNDetectFaceLandmarksRequest()
        try VNImageRequestHandler(ciImage: image, options: [:]).perform([request])
        return (request.results ?? []).compactMap { face -> Portrait? in
            guard let marks = face.landmarks else { return nil }
            func bounds(_ region: VNFaceLandmarkRegion2D?) -> CGRect {
                guard let region, region.pointCount > 1 else { return .zero }
                return region.normalizedPoints.reduce(CGRect.null) { rect, point in
                    let b = face.boundingBox
                    return rect.union(
                        CGRect(
                            x: b.minX + point.x * b.width,
                            y: b.minY + point.y * b.height, width: 0, height: 0))
                }
            }
            return Portrait(
                box: face.boundingBox, left: bounds(marks.leftEye),
                right: bounds(marks.rightEye), mouth: bounds(marks.outerLips),
                inner: bounds(marks.innerLips), nose: bounds(marks.nose))
        }.sorted { $0.box.midX < $1.box.midX }
    }

    func map(_ transform: (CGRect) -> CGRect) -> Portrait {
        Portrait(
            box: transform(box), left: transform(left), right: transform(right),
            mouth: transform(mouth), inner: transform(inner), nose: transform(nose))
    }

    func smooth(after last: Portrait) -> Portrait {
        var old = [last.box, last.left, last.right, last.mouth, last.inner, last.nose].makeIterator()
        return map { rect in
            guard let prior = old.next(), !prior.isEmpty, !rect.isEmpty else { return rect }
            return CGRect(
                x: rect.minX * 0.55 + prior.minX * 0.45, y: rect.minY * 0.55 + prior.minY * 0.45,
                width: rect.width * 0.55 + prior.width * 0.45, height: rect.height * 0.55 + prior.height * 0.45)
        }
    }
}

// One tracker per render stream. Drop continuity across seeks and scene jumps.
final class FaceStream: @unchecked Sendable {
    private let mutex = NSLock()
    private var time = -1.0
    private var last: [Portrait] = []

    func detect(_ image: CIImage, at seconds: Double, stabilize: Bool) throws -> [Portrait] {
        mutex.lock()
        defer { mutex.unlock() }
        let delta = seconds - time
        if delta >= 0 && delta < 0.075 && !last.isEmpty { return last }
        var faces = try Portrait.find(image)
        if stabilize && delta > 0 && delta < 0.3 {
            var pool = last
            for index in faces.indices {
                let box = faces[index].box
                func distance(_ face: Portrait) -> CGFloat {
                    hypot(face.box.midX - box.midX, face.box.midY - box.midY)
                }
                if let match = pool.indices.min(by: { distance(pool[$0]) < distance(pool[$1]) }),
                    distance(pool[match]) < box.width * 0.35
                {
                    faces[index] = faces[index].smooth(after: pool.remove(at: match))
                }
            }
        }
        last = faces
        time = seconds
        return faces
    }
}
