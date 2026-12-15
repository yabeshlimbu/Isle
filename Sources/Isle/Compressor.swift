import Foundation
import ImageIO
import UniformTypeIdentifiers

/// How small the user wants each photo.
enum CompressTarget: Equatable {
    /// The smallest file that still looks identical to the original.
    case sameLook
    /// Each photo at most this many bytes, at the highest quality that fits.
    case maxBytes(Int)
}

/// Makes photos smaller.
///
/// **Same look**
/// - PNG is compressed losslessly: every pixel is checked to be identical.
/// - JPG / HEIC can't be shrunk bit-for-bit with the system encoders, so they're
///   re-encoded and measured against the original. A version is kept only when it
///   is at least `minPSNR` dB (no visible difference) and actually smaller.
///
/// **Max size**
/// 1. If the same-look version already fits, that's used.
/// 2. Otherwise the highest encoder quality that fits is found by bisection.
/// 3. That's repeated at a few lower resolutions, and whichever version measures
///    closest to the original (scaled back up, PSNR) wins: full resolution is kept
///    unless squeezing it in would look worse than a slightly smaller, cleaner photo.
/// PNGs that can't reach the size losslessly become JPG (or HEIC if they have
/// transparency, which JPG can't store).
///
/// Colour profile and metadata (date, location, camera, orientation) are always kept;
/// depth data and HDR gain maps are kept at full resolution. Originals are never
/// touched; results are saved next to them as "Name compressed.ext".
extension Converter {
    /// Peak signal-to-noise ratio a "same look" re-encode must reach. 45 dB is well
    /// past the point where differences can be seen, even zoomed in.
    static let minPSNR = 45.0
    /// Qualities tried from smallest file to largest; the first one that passes wins.
    static let lossyQualities: [Double] = [0.7, 0.78, 0.85, 0.9]
    /// Savings below this aren't worth an extra file.
    static let minSaving = 0.03
    /// Lowest encoder quality ever used; below this JPG/HEIC fall apart into blocks.
    static let minQuality = 0.2
    /// Highest quality searched when fitting a size (above this files balloon for no visible gain).
    static let maxFitQuality = 0.92
    /// Resolution steps tried when full size can't fit at a good quality.
    static let scaleSteps: [CGFloat] = [1, 0.85, 0.72, 0.6, 0.5, 0.4, 0.32, 0.25, 0.2, 0.15, 0.1]

    struct CompressResult {
        let url: URL
        let before: Int
        let after: Int
        /// PSNR against the original, when compared at the same resolution.
        let psnr: Double?
        /// New pixel size if the photo had to be scaled down.
        let resized: CGSize?
    }

    private enum Outcome {
        case saved(CompressResult)
        case alreadySmall      // nothing to gain
        case cantFit           // couldn't reach the requested size
        case failed
    }

    func compress(_ urls: [URL], target: CompressTarget = .sameLook) {
        let images = urls.filter(Self.isImage)
        guard !images.isEmpty else { return finish(.failed("Those files aren't photos")) }
        let supported = images.filter { ImageFormat.of($0) != nil }
        let unsupported = images.count - supported.count
        guard !supported.isEmpty else { return finish(.failed("Only JPG, HEIC and PNG can be compressed")) }

        status = .working("Compressing \(plural(supported.count, "photo"))…")
        queue.async { [weak self] in
            var results: [CompressResult] = []
            var alreadySmall = 0, cantFit = 0, failed = 0
            for (i, url) in supported.enumerated() {
                if supported.count > 1 {
                    DispatchQueue.main.async { self?.status = .working("Compressing \(i + 1) of \(supported.count)…") }
                }
                autoreleasepool {
                    switch Self.compressOne(url, target: target) {
                    case .saved(let r): results.append(r)
                    case .alreadySmall: alreadySmall += 1
                    case .cantFit: cantFit += 1
                    case .failed: failed += 1
                    }
                }
            }

            var message: String
            if results.isEmpty {
                switch target {
                case .sameLook:
                    message = supported.count == 1 ? "Already as small as it gets" : "Already as small as they get"
                case .maxBytes(let limit):
                    message = alreadySmall > 0 ? "Already under \(Self.bytes(limit))" : "Couldn't get under \(Self.bytes(limit))"
                }
            } else {
                let before = results.reduce(0) { $0 + $1.before }
                let after = results.reduce(0) { $0 + $1.after }
                message = "Compressed \(plural(results.count, "photo")) · \(Self.bytes(before)) → \(Self.bytes(after))"
                if let worst = results.compactMap(\.psnr).min() { message += " · \(Self.qualityLabel(worst))" }
                let resized = results.filter { $0.resized != nil }
                if results.count == 1, let size = resized.first?.resized {
                    message += " · resized to \(Int(size.width))×\(Int(size.height))"
                } else if !resized.isEmpty {
                    message += " · \(resized.count) resized to fit"
                }
                if alreadySmall > 0 { message += " · \(alreadySmall) already small" }
            }
            if case .maxBytes(let limit) = target, cantFit > 0, !results.isEmpty {
                message += " · \(cantFit) couldn't get under \(Self.bytes(limit))"
            }
            if failed > 0 { message += " · \(failed) failed" }
            if unsupported > 0 { message += " · \(unsupported) skipped" }

            DispatchQueue.main.async {
                self?.finish(results.isEmpty ? .failed(message) : .done(message, results.map(\.url)))
            }
        }
    }

    static func qualityLabel(_ psnr: Double) -> String {
        switch psnr {
        case .infinity: return "pixel-identical"
        case 45...: return "no visible change"
        case 40..<45: return "excellent quality"
        case 36..<40: return "very good quality"
        case 32..<36: return "good quality"
        default: return "fair quality"
        }
    }

    // MARK: One file

    private static func compressOne(_ url: URL, target: CompressTarget) -> Outcome {
        guard let format = ImageFormat.of(url),
              let originalSize = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetCount(source) > 0,
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let original = Pixels(image) else { return .failed }
        let props = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]) ?? [:]

        // The best a photo can do without any visible change.
        let sameLook: Data? = format == .png
            ? losslessPNG(image, pixels: original, props: props)
            : visuallyLossless(format: format, image: image, source: source, props: props,
                               original: original, limit: originalSize)
        let sameLookPSNR: Double = format == .png ? .infinity : minPSNR
        let worthIt = { (data: Data) in Double(data.count) < Double(originalSize) * (1 - minSaving) }

        func save(_ data: Data, ext: String, psnr: Double?, resized: CGSize?) -> Outcome {
            guard let out = write(data, nextTo: url, ext: ext) else { return .failed }
            return .saved(CompressResult(url: out, before: originalSize, after: data.count, psnr: psnr, resized: resized))
        }

        switch target {
        case .sameLook:
            guard let data = sameLook, worthIt(data) else { return .alreadySmall }
            return save(data, ext: url.pathExtension, psnr: sameLookPSNR, resized: nil)

        case .maxBytes(let limit):
            if let data = sameLook, data.count <= limit, worthIt(data) {
                return save(data, ext: url.pathExtension, psnr: sameLookPSNR, resized: nil)
            }
            if originalSize <= limit { return .alreadySmall }

            // PNG can't go lossy: switch to JPG, or HEIC to keep transparency.
            let outFormat: ImageFormat = format != .png ? format
                : (hasAlpha(image) && !original.isOpaque ? .heic : .jpg)
            let ext = outFormat == format ? url.pathExtension : outFormat.ext
            var baseProps = props
            baseProps.removeValue(forKey: kCGImagePropertyPNGDictionary)

            guard let fit = fitSize(image, original: original, format: outFormat,
                                    source: format == .png ? nil : source, props: baseProps, limit: limit)
            else { return .cantFit }
            return save(fit.data, ext: ext, psnr: fit.psnr, resized: fit.scale == 1 ? nil : fit.size)
        }
    }

    /// The encode of at most `limit` bytes that looks closest to the original.
    ///
    /// Each resolution step gets its best-fitting quality; that result is scaled back up
    /// to full size and compared with the original (PSNR). Lower resolution only wins
    /// when it genuinely looks closer than cramming full resolution into the size.
    private static func fitSize(_ image: CGImage, original: Pixels, format: ImageFormat,
                                source: CGImageSource?, props: [CFString: Any], limit: Int)
        -> (data: Data, scale: CGFloat, size: CGSize, psnr: Double)? {
        var best: (data: Data, scale: CGFloat, size: CGSize, psnr: Double)?
        for scale in scaleSteps {
            guard let img = scale == 1 ? image : resize(image, width: Int(CGFloat(image.width) * scale),
                                                        height: Int(CGFloat(image.height) * scale)) else { continue }
            let p = scale == 1 ? props : resizedProps(props, img)
            let aux = scale == 1 ? source : nil   // depth / gain maps only match full size
            guard let fit = bestQuality(img, format: format, props: p, aux: aux, limit: limit) else {
                continue   // doesn't fit even at the lowest quality: try smaller
            }
            guard let decoded = decode(fit.data),
                  let full = scale == 1 ? decoded : resize(decoded, width: image.width, height: image.height),
                  let pixels = Pixels(full) else { continue }
            let psnr = original.psnr(to: pixels)
            if let b = best, psnr <= b.psnr { break }   // shrinking further only looks worse
            best = (fit.data, scale, CGSize(width: img.width, height: img.height), psnr)
            if fit.quality >= maxFitQuality { break }    // top quality already; smaller can't beat it
        }
        return best
    }

    /// Bisects encoder quality for the largest value whose file fits in `limit`.
    private static func bestQuality(_ image: CGImage, format: ImageFormat, props: [CFString: Any],
                                    aux: CGImageSource?, limit: Int) -> (data: Data, quality: Double)? {
        func encodeAt(_ q: Double) -> Data? {
            var p = props
            p[kCGImageDestinationLossyCompressionQuality] = q
            return encode(image, as: format.type, props: p, auxiliaryFrom: aux)
        }
        guard let floor = encodeAt(minQuality), floor.count <= limit else { return nil }
        if let top = encodeAt(maxFitQuality), top.count <= limit { return (top, maxFitQuality) }
        var best = (floor, minQuality), low = minQuality, high = maxFitQuality
        for _ in 0..<6 {   // ±0.006 quality: finer steps don't change the look
            let mid = (low + high) / 2
            if let data = encodeAt(mid), data.count <= limit { best = (data, mid); low = mid } else { high = mid }
        }
        return best
    }

    /// Smallest JPG/HEIC encode that still looks identical to the original.
    private static func visuallyLossless(format: ImageFormat, image: CGImage, source: CGImageSource,
                                         props: [CFString: Any], original: Pixels, limit: Int) -> Data? {
        for quality in lossyQualities {
            var p = props
            p[kCGImageDestinationLossyCompressionQuality] = quality
            guard let data = encode(image, as: format.type, props: p, auxiliaryFrom: source) else { continue }
            if data.count >= limit { return nil }      // higher qualities will only be bigger
            guard let decoded = decode(data), let pixels = Pixels(decoded),
                  original.psnr(to: pixels) >= minPSNR else { continue }
            return data
        }
        return nil
    }

    /// PNG re-encoded with the strongest filters. If the alpha channel is unused it's
    /// dropped. The result must decode to exactly the same pixels.
    private static func losslessPNG(_ image: CGImage, pixels: Pixels, props: [CFString: Any]) -> Data? {
        var image = image
        if image.bitsPerComponent == 8, hasAlpha(image), pixels.isOpaque, let flat = dropAlpha(image) {
            image = flat
        }
        var p = props
        var png = (p[kCGImagePropertyPNGDictionary] as? [CFString: Any]) ?? [:]
        png[kCGImagePropertyPNGCompressionFilter] = 0xF8   // IMAGEIO_PNG_ALL_FILTERS (macro not bridged to Swift)
        p[kCGImagePropertyPNGDictionary] = png
        guard let data = encode(image, as: .png, props: p, auxiliaryFrom: nil),
              let decoded = decode(data), let check = Pixels(decoded), check == pixels else { return nil }
        return data
    }

    // MARK: Encoding helpers

    private static func encode(_ image: CGImage, as type: UTType, props: [CFString: Any],
                               auxiliaryFrom source: CGImageSource?) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        if let source {
            // Depth, portrait matte and HDR gain map ride along unchanged.
            for kind in auxiliaryTypes {
                if let info = CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kind) {
                    CGImageDestinationAddAuxiliaryDataInfo(dest, kind, info)
                }
            }
        }
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }

    private static var auxiliaryTypes: [CFString] {
        var kinds = [kCGImageAuxiliaryDataTypeDepth, kCGImageAuxiliaryDataTypeDisparity,
                     kCGImageAuxiliaryDataTypePortraitEffectsMatte, kCGImageAuxiliaryDataTypeHDRGainMap]
        if #available(macOS 15, *) { kinds.append(kCGImageAuxiliaryDataTypeISOGainMap) }
        return kinds
    }

    private static func decode(_ data: Data) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    private static func dropAlpha(_ image: CGImage) -> CGImage? {
        guard let space = image.colorSpace,
              let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return ctx.makeImage()
    }

    /// High-quality resample that keeps the colour space (and transparency, if any).
    private static func resize(_ image: CGImage, width: Int, height: Int) -> CGImage? {
        let w = max(1, width), h = max(1, height)
        guard let space = image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let alpha = hasAlpha(image) ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: alpha.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }

    /// Metadata with the pixel dimensions updated for a resized image.
    private static func resizedProps(_ props: [CFString: Any], _ image: CGImage) -> [CFString: Any] {
        var p = props
        if var exif = p[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            exif[kCGImagePropertyExifPixelXDimension] = image.width
            exif[kCGImagePropertyExifPixelYDimension] = image.height
            p[kCGImagePropertyExifDictionary] = exif
        }
        p.removeValue(forKey: kCGImagePropertyPixelWidth)
        p.removeValue(forKey: kCGImagePropertyPixelHeight)
        return p
    }

    private static func write(_ data: Data, nextTo url: URL, ext: String) -> URL? {
        let name = url.deletingPathExtension().lastPathComponent + " compressed"
        for folder in [url.deletingLastPathComponent(), fallbackFolder] {
            let out = uniqueURL(in: folder, name: name, ext: ext)
            if (try? data.write(to: out, options: .withoutOverwriting)) != nil {
                // Keep the original's dates so it sorts the same in Photos / Finder.
                if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) {
                    let dates = attrs.filter { $0.key == .creationDate || $0.key == .modificationDate }
                    try? FileManager.default.setAttributes(dates, ofItemAtPath: out.path)
                }
                return out
            }
        }
        return nil
    }

    static func bytes(_ n: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file)
    }

    static func fileSize(_ url: URL) -> Int {
        (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
    }

    /// Photos the compressor can work on.
    static func isCompressible(_ url: URL) -> Bool { isImage(url) && ImageFormat.of(url) != nil }
}

/// An image drawn into plain 8-bit RGBA so two images can be compared pixel by pixel.
private struct Pixels: Equatable {
    let width: Int
    let height: Int
    let rgba: [UInt8]

    init?(_ image: CGImage) {
        let w = image.width, h = image.height
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var buffer = [UInt8](repeating: 0, count: w * h * 4)
        let ok = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .none
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        width = w
        height = h
        rgba = buffer
    }

    var isOpaque: Bool {
        rgba.withUnsafeBufferPointer { p in
            var i = 3
            while i < p.count { if p[i] != 255 { return false }; i += 4 }
            return true
        }
    }

    /// Peak signal-to-noise ratio over the colour channels (higher = closer; ∞ = identical).
    func psnr(to other: Pixels) -> Double {
        guard width == other.width, height == other.height else { return 0 }
        var sum: UInt64 = 0
        rgba.withUnsafeBufferPointer { a in
            other.rgba.withUnsafeBufferPointer { b in
                var i = 0
                while i < a.count {
                    for c in 0..<3 {
                        let d = Int(a[i + c]) - Int(b[i + c])
                        sum &+= UInt64(d * d)
                    }
                    i += 4
                }
            }
        }
        if sum == 0 { return .infinity }
        let mse = Double(sum) / Double(width * height * 3)
        return 10 * log10(255 * 255 / mse)
    }
}
