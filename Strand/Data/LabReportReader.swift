import CoreImage
import Foundation
import ImageIO
import PDFKit
import StrandImport
import UniformTypeIdentifiers
import Vision

/// Turns the pages of a report into words on this device: a picture through the system's text recognition, a PDF through its own
/// text, or as pictures when it is a scan. Every picture is read twice, once as it is and once enlarged with more contrast,
/// because what both readings agree on is what `LabReport` calls certain. Keeps nothing and sends nothing.
///
/// Analysis migration required: no.
enum LabReportReader {
    struct Pages: Sendable { var answer: LabReport.Answer; var count: Int }

    /// Several PDF pages of text cost nothing; pictures stop at `LabReportSheet.maxPages`.
    private static let textPages = 40
    /// Enough for print on a page, small enough for the memory of a phone.
    private static let longSide = 3_500

    /// Nil when it is no file this can open.
    static func read(file url: URL, language: String) async -> Pages? {
        await Task.detached(priority: .userInitiated) {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) == true else {
                guard let data = try? Data(contentsOf: url), let image = upright(data) else { return nil }
                return scan([image], count: 1, language: language)
            }
            guard let document = PDFDocument(url: url), document.pageCount > 0 else { return nil }
            let text = (0..<min(document.pageCount, textPages)).compactMap { document.page(at: $0)?.string }.joined(separator: "\n")
            if text.contains(where: \.isNumber), text.contains(where: \.isLetter) { return Pages(answer: LabReport.read(text, language: language), count: 0) }
            let images = (0..<min(document.pageCount, LabReportSheet.maxPages)).compactMap { document.page(at: $0)?.pageRef.flatMap(drawn) }
            return images.isEmpty ? nil : scan(images, count: document.pageCount, language: language)
        }.value
    }

    /// Photos in the order of the pages; nil when none of them is a picture.
    static func read(photos: [Data], language: String) async -> Pages? {
        await Task.detached(priority: .userInitiated) {
            let images = photos.prefix(LabReportSheet.maxPages).compactMap(upright)
            return images.isEmpty ? nil : scan(images, count: photos.count, language: language)
        }.value
    }

    private static func scan(_ images: [CGImage], count: Int, language: String) -> Pages {
        var plain: [LabScanWord] = [], strong: [LabScanWord] = []
        for (page, image) in images.enumerated() {
            plain += words(image, page: page, width: Double(image.width), height: Double(image.height), corrects: true)
            // The second reading reports its places in the pixels of the first.
            if let better = stronger(image) { strong += words(better, page: page, width: Double(image.width), height: Double(image.height), corrects: false) }
        }
        return Pages(answer: LabReport.read(scans: strong.isEmpty ? [plain] : [plain, strong], language: language), count: count)
    }

    private static func words(_ image: CGImage, page: Int, width: Double, height: Double, corrects: Bool) -> [LabScanWord] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = corrects
        request.automaticallyDetectsLanguage = true
        guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil else { return [] }
        return (request.results ?? []).flatMap { line -> [LabScanWord] in
            guard let best = line.topCandidates(1).first else { return [] }
            return best.string.split(separator: " ").map { word in
                // Without a place of its own a word stands where its letters would in the line.
                let from = Double(best.string.distance(from: best.string.startIndex, to: word.startIndex)), all = Double(max(1, best.string.count))
                var box = line.boundingBox
                if let own = try? best.boundingBox(for: word.startIndex..<word.endIndex), own.boundingBox.width < line.boundingBox.width * 0.98 || word.count == best.string.count {
                    box = own.boundingBox
                } else {
                    box.origin.x += box.width * from / all
                    box.size.width *= Double(word.count) / all
                }
                return LabScanWord(text: String(word), x: box.minX * width, y: (1 - box.maxY) * height, width: box.width * width, height: box.height * height,
                                   confidence: Double(best.confidence) * 100, page: page)
            }
        }
    }

    // MARK: Pictures

    /// Upright, whatever way the phone was held, and no larger than needed.
    private static func upright(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: longSide,
        ] as CFDictionary)
    }

    /// A page as a picture, turned the way it is meant to be read.
    private static func drawn(_ page: CGPDFPage) -> CGImage? {
        let box = page.getBoxRect(.mediaBox), turned = page.rotationAngle % 180 != 0
        let size = turned ? CGSize(width: box.height, height: box.width) : box.size
        let scale = min(3, Double(longSide) / max(size.width, size.height, 1))
        guard let context = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        context.scaleBy(x: scale, y: scale)
        context.concatenate(page.getDrawingTransform(.mediaBox, rect: CGRect(origin: .zero, size: size), rotate: 0, preserveAspectRatio: true))
        context.drawPDFPage(page)
        return context.makeImage()
    }

    private static func stronger(_ image: CGImage) -> CGImage? {
        let scale = min(1.5, Double(longSide) * 1.3 / Double(max(image.width, image.height)))
        let out = CIImage(cgImage: image)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0, kCIInputContrastKey: 1.35])
            .applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: scale])
        return CIContext().createCGImage(out, from: out.extent.integral)
    }
}
