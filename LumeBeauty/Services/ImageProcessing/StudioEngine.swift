import CoreImage
import LumeCore
import UIKit

enum StudioError: LocalizedError {
    case media, render, denied, unavailable, purchase, waiting, premium
    var errorDescription: String? {
        switch self {
        case .media: return String(localized: "Cannot read this file")
        case .render: return String(localized: "Export failed")
        case .denied: return String(localized: "Allow access in Settings")
        case .unavailable: return String(localized: "Unavailable on this device")
        case .purchase: return String(localized: "Purchase not verified")
        case .waiting: return String(localized: "Purchase pending")
        case .premium: return String(localized: "Premium required")
        }
    }
}

extension CIImage {
    var aligned: CIImage {
        transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
    }
    func limited(_ edge: CGFloat) -> CIImage {
        let ratio = min(1, edge / max(extent.width, extent.height))
        return transformed(by: CGAffineTransform(scaleX: ratio, y: ratio))
    }
}

enum StudioEngine {
    static let context = CIContext(options: [.cacheIntermediates: false])

    static func frame(_ image: CIImage) throws -> CGImage {
        guard let output = context.createCGImage(image, from: image.extent) else { throw StudioError.render }
        return output
    }

    static func color(_ source: CIImage, _ v: [Tool: Double]) -> CIImage {
        func t(_ k: Tool) -> Double { (v[k] ?? 0) / 100 }
        var img = source
        let box = source.extent
        let unit = max(box.width, box.height) / 1200
        func filter(_ name: String, _ params: [String: Any]) {
            img = img.applyingFilter(name, parameters: params).cropped(to: box)
        }
        if t(.noise) > 0 {
            filter("CINoiseReduction", ["inputNoiseLevel": 0.07 * t(.noise), "inputSharpness": 0.35])
        }
        if t(.exposure) != 0 { filter("CIExposureAdjust", ["inputEV": t(.exposure) * 2]) }
        if t(.warmth) != 0 || t(.tint) != 0 {
            filter(
                "CITemperatureAndTint",
                [
                    "inputNeutral": CIVector(x: 6500, y: 0),
                    "inputTargetNeutral": CIVector(x: 6500 - 2800 * t(.warmth), y: 120 * t(.tint)),
                ])
        }
        if t(.shadows) != 0 || t(.highlights) != 0 {
            filter(
                "CIHighlightShadowAdjust",
                ["inputShadowAmount": t(.shadows), "inputHighlightAmount": 1 - t(.highlights)])
        }
        if t(.vibrance) != 0 { filter("CIVibrance", ["inputAmount": t(.vibrance)]) }
        if t(.contrast) != 0 || t(.brightness) != 0 || t(.saturation) != 0 {
            filter(
                "CIColorControls",
                [
                    "inputBrightness": t(.brightness) * 0.45, "inputContrast": 1 + 0.65 * t(.contrast),
                    "inputSaturation": 1 + t(.saturation),
                ])
        }
        if t(.sharp) > 0 { filter("CISharpenLuminance", ["inputSharpness": t(.sharp) * 1.6]) }
        if t(.clarity) > 0 {
            filter("CIUnsharpMask", ["inputRadius": 9 * unit, "inputIntensity": t(.clarity) * 0.7])
        }
        if t(.vignette) > 0 { filter("CIVignette", ["inputIntensity": t(.vignette) * 2, "inputRadius": 1.5]) }
        if t(.grain) > 0, let grain = CIFilter(name: "CIRandomGenerator")?.outputImage {
            let g = grain.cropped(to: box).applyingFilter("CIColorControls", parameters: ["inputSaturation": 0])
            let layer = g.applyingFilter("CISoftLightBlendMode", parameters: ["inputBackgroundImage": img])
            img = mix(img, layer, t(.grain) * 0.62)
        }
        return img
    }

    static func mix(_ base: CIImage, _ output: CIImage, _ strength: Double) -> CIImage {
        base.applyingFilter(
            "CIDissolveTransition", parameters: ["inputTargetImage": output, "inputTime": strength]
        ).cropped(to: base.extent)
    }

    static func render(_ input: CIImage, _ recipe: Recipe, faces: [Portrait], movie: Bool = false) -> CIImage {
        var image = input.aligned
        let box = image.extent
        for (index, face) in faces.enumerated() {
            guard let settings = recipe.faces[movie ? 0 : index], !settings.isEmpty else { continue }
            let pixels = face.map { $0.applying(CGAffineTransform(scaleX: box.width, y: box.height)) }
            image = retouch(image, pixels, settings)
        }
        if recipe.enhanced {
            for adjustment in image.autoAdjustmentFilters(options: [.redEye: false]) {
                adjustment.setValue(image, forKey: kCIInputImageKey)
                if let adjusted = adjustment.outputImage { image = mix(image, adjusted, 0.65) }
            }
            image = color(image, [.sharp: 28, .clarity: 15, .noise: 12])
        }
        if let look = Look.all.first(where: { $0.name == recipe.look }) {
            image = mix(image, color(image, look.values), recipe.strength / 100)
        }
        image = color(image, recipe.values)
        if movie { return image }
        if recipe.turns != 0 {
            image = image.oriented([.up, .right, .down, .left][recipe.turns % 4]).aligned
        }
        if recipe.mirror { image = image.oriented(.upMirrored).aligned }
        if recipe.aspect > 0 {
            let b = image.extent
            let w = min(b.width, b.height * recipe.aspect)
            let h = w / recipe.aspect
            image =
                image.cropped(
                    to: CGRect(x: b.midX - w / 2, y: b.midY - h / 2, width: w, height: h).integral.intersection(b)
                ).aligned
        }
        let b = image.extent
        let size = min(b.width, b.height) * 0.036
        guard !recipe.points.isEmpty else { return image }
        let patch = image.applyingFilter("CIMedianFilter").clampedToExtent().applyingGaussianBlur(
            sigma: size * 0.18)
        for point in recipe.points {
            let spot = CGRect(
                x: point.x * b.width - size / 2, y: (1 - point.y) * b.height - size / 2, width: size, height: size)
            image = blend(image, patch, mask(spot, b), recipe.get(.spot) / 100)
        }
        return image
    }

    static func mask(_ oval: CGRect, _ box: CGRect) -> CIImage {
        let black = CIImage(color: .black).cropped(to: box)
        guard !oval.isEmpty,
            let gradient = CIFilter(
                name: "CIRadialGradient",
                parameters: [
                    "inputCenter": CIVector(x: 0, y: 0), "inputRadius0": 0.53, "inputRadius1": 1.0,
                    "inputColor0": CIColor.white, "inputColor1": CIColor.black,
                ])?.outputImage
        else { return black }
        return gradient.transformed(
            by: CGAffineTransform(translationX: oval.midX, y: oval.midY)
                .scaledBy(x: oval.width / 2, y: oval.height / 2)
        ).cropped(to: box)
    }

    static func blend(_ base: CIImage, _ effect: CIImage, _ area: CIImage, _ amount: Double) -> CIImage {
        guard amount > 0 else { return base }
        let layer = effect.applyingFilter(
            "CIBlendWithMask", parameters: ["inputBackgroundImage": base, "inputMaskImage": area])
        return mix(base, layer, amount)
    }

    static func retouch(_ input: CIImage, _ f: Portrait, _ v: [Tool: Double]) -> CIImage {
        func t(_ k: Tool) -> Double { (v[k] ?? 0) / 100 }
        var img = input
        guard v.values.contains(where: { $0 > 0 }) else { return input }
        let b = input.extent
        let w = f.box.width
        let eyes = [f.left, f.right].filter { !$0.isEmpty }
        func expand(_ r: CGRect, _ dx: CGFloat, _ dy: CGFloat) -> CGRect {
            r.isEmpty ? .zero : r.insetBy(dx: -w * dx, dy: -w * dy)
        }
        var skin = mask(expand(f.box, 0.025, 0.09), b)
        for part in eyes + [f.mouth] where !part.isEmpty {
            skin = skin.applyingFilter(
                "CIMultiplyCompositing",
                parameters: [
                    "inputBackgroundImage": mask(expand(part, 0.055, 0.065), b).applyingFilter("CIColorInvert")
                ])
        }
        if t(.skin) + t(.texture) > 0 {
            let smooth = img.clampedToExtent().applyingFilter(
                "CINoiseReduction",
                parameters: [
                    "inputNoiseLevel": 0.08, "inputSharpness": 0.35,
                ]
            ).applyingGaussianBlur(sigma: max(0.5, w * 0.005)).cropped(to: b)
            let detailed = smooth.applyingFilter(
                "CIUnsharpMask", parameters: ["inputRadius": w * 0.012, "inputIntensity": 0.55])
            img = blend(img, smooth, skin, t(.skin) * 0.68)
            img = blend(img, detailed, skin, t(.texture) * 0.52)
        }
        img = blend(img, color(img, [.brightness: 12, .saturation: -9, .warmth: 8]), skin, t(.tone))
        img = blend(img, color(img, [.highlights: 80]), skin, t(.shine))
        for eye in eyes {
            let below = expand(eye, 0.026, 0.023).offsetBy(dx: 0, dy: -w * 0.095)
            img = blend(img, color(img, [.shadows: 55, .exposure: 15]), mask(below, b), t(.circles))
            img = blend(
                img, color(img, [.sharp: 65, .contrast: 24, .exposure: 10]), mask(expand(eye, 0.02, 0.015), b),
                t(.eyes))
            let cheek = expand(eye, 0.09, 0.09).offsetBy(dx: 0, dy: -w * 0.21)
            img = blend(img, color(img, [.tint: 48, .warmth: 22, .saturation: 24]), mask(cheek, b), t(.blush))
        }
        let mouth = mask(expand(f.mouth, 0.01, 0.015), b)
        let inside = mask(f.inner, b)
        let lips = mouth.applyingFilter(
            "CIMultiplyCompositing", parameters: ["inputBackgroundImage": inside.applyingFilter("CIColorInvert")])
        img = blend(img, color(img, [.tint: 60, .saturation: 53, .warmth: 18]), lips, t(.lips))
        if f.inner.height > 0.028 * w {
            let light = img.applyingFilter(
                "CIColorControls", parameters: ["inputSaturation": 0, "inputContrast": 6])
            let teeth = inside.applyingFilter("CIMultiplyCompositing", parameters: ["inputBackgroundImage": light])
            img = blend(img, color(img, [.saturation: -55, .brightness: 17]), teeth, t(.teeth))
        }
        func warp(_ rect: CGRect, _ radius: CGFloat, _ amount: Double) {
            guard !rect.isEmpty, amount != 0 else { return }
            img = img.clampedToExtent().applyingFilter(
                "CIBumpDistortion",
                parameters: [
                    "inputCenter": CIVector(x: rect.midX, y: rect.midY), "inputRadius": w * radius,
                    "inputScale": amount,
                ]
            ).cropped(to: b)
        }
        for eye in eyes { warp(eye, 0.2, 0.21 * t(.eyeSize)) }
        warp(f.nose, 0.21, -0.17 * t(.nose))
        warp(f.mouth, 0.24, 0.17 * t(.lipSize))
        warp(f.box.offsetBy(dx: 0, dy: -f.box.height * 0.32), 0.49, -0.11 * t(.jaw))
        return img
    }
}
