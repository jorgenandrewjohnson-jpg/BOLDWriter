import AppKit
import PDFKit
import XCTest
@testable import BOLDWriter

@MainActor
final class IntegratedPublishingArtworkTests: XCTestCase {
    private func asymmetricPNG(left: NSColor, right: NSColor) throws -> Data {
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil,
            pixelsWide: 40, pixelsHigh: 20, bitsPerSample: 8, samplesPerPixel: 3,
            hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0))
        for y in 0..<20 {
            for x in 0..<40 { bitmap.setColor(x < 20 ? left : right, atX: x, y: y) }
        }
        return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    }

    func testLinkedCoverAndFlippedColumnArtworkSurviveNativeDOCXAndPDFWorkflow() throws {
        _ = NSApplication.shared
        let original = try asymmetricPNG(
            left: NSColor(deviceRed: 1, green: 0, blue: 0, alpha: 1),
            right: NSColor(deviceRed: 0, green: 0, blue: 1, alpha: 1))
        let replacement = try asymmetricPNG(
            left: NSColor(deviceRed: 0, green: 0.8, blue: 0, alpha: 1),
            right: NSColor(deviceRed: 0.9, green: 0, blue: 0.8, alpha: 1))

        var cover = CoverProject(width: 2, height: 3)
        cover.dpi = 72
        var root = CoverLayer(kind: .image, name: "Cover art",
                              frame: CoverRect(x: 0.1, y: 0.1, width: 0.35, height: 0.25))
        root.imageData = original
        cover.layers = [root]
        let copyID = try XCTUnwrap(CoverProjectOperations.apply("duplicate-linked-image", to: &cover,
            arguments: ["layerID": root.id.uuidString]).first)
        let copyIndex = try XCTUnwrap(cover.layers.firstIndex(where: { $0.id == copyID }))
        cover.layers[copyIndex].frame = CoverRect(x: 0.55, y: 0.55, width: 0.3, height: 0.2)
        cover.layers = try CoverEditorEngine.replacingSharedImageContents(
            in: cover.layers, selectedID: copyID, data: replacement)
        XCTAssertEqual(cover.layers.map(\.imageData), [replacement, replacement])
        XCTAssertNotNil(NSBitmapImageRep(data: try CoverArtwork.export(cover, format: "png")))

        var settings = PageSettings()
        settings.paper = .custom
        settings.customPaperSize = CGSize(width: 396, height: 612)
        settings.leftMargin = 54
        settings.rightMargin = 54
        settings.columnCount = 2
        settings.columnSpacing = 18
        let geometry = try PageGeometry(settings)
        let text = NSAttributedString(string: (0..<100).map { "Illustrated line \($0)\n" }.joined(),
                                      attributes: [.font: NSFont.systemFont(ofSize: 12)])
        let canvas = PaginatedEditor(text: text)
        canvas.configure(printLayout: true, settings: settings, zoom: 1, viewportWidth: 900)
        canvas.finishPagination()
        let characters = text.string as NSString
        let secondColumnLocation = try XCTUnwrap((0..<100).compactMap { line -> Int? in
            let location = characters.range(of: "Illustrated line \(line)\n").location
            guard location != NSNotFound,
                  let target = canvas.physicalAnchorOrigin(anchor: .paragraph, location: location),
                  target.pageIndex == 0,
                  target.origin.x > geometry.columnOriginX(for: 1) - 1 else { return nil }
            return location
        }.first)

        let legacyTemplate = FloatingImage(assetName: "earlier-art.png", imageData: original,
            anchor: .paragraph, anchorLocation: 0, x: 114, y: 80,
            anchorOffsetX: 6, anchorOffsetY: 10, width: 20, height: 10)
        var legacyJSON = try XCTUnwrap(JSONSerialization.jsonObject(
            with: JSONEncoder().encode(legacyTemplate)) as? [String: Any])
        legacyJSON.removeValue(forKey: "anchorCoordinateVersion")
        let legacy = try JSONDecoder().decode(FloatingImage.self,
            from: JSONSerialization.data(withJSONObject: legacyJSON))
        let flipped = FloatingImage(assetName: "manuscript-art.png", imageData: replacement,
            anchor: .paragraph, anchorLocation: secondColumnLocation,
            x: 0, y: 0, anchorOffsetX: 8, anchorOffsetY: 4,
            width: 20, height: 10, flipHorizontal: true, flipVertical: true)

        var metadata = DocumentMetadata(title: "Disposable illustrated book")
        metadata.page = settings
        metadata.coverProjects = [cover]
        metadata.activeCoverProjectID = cover.id
        metadata.floatingImages = [legacy, flipped]
        let package = try BOLDWriterDocument.packageWrapper(text: text, metadata: metadata)
        let reopened = try BOLDWriterDocument(fileWrapper: package, contentType: .boldWriterDocument)
        let savedCover = try XCTUnwrap(reopened.metadata.coverProjects?.first)
        XCTAssertEqual(savedCover.layers.map(\.imageData), [replacement, replacement])
        XCTAssertEqual(savedCover.layers[1].linkSourceID, root.id)
        XCTAssertEqual(savedCover.layers[1].frame, cover.layers[1].frame)
        XCTAssertNotNil(NSBitmapImageRep(data: try CoverArtwork.export(savedCover, format: "png")))
        let savedImages = try XCTUnwrap(reopened.metadata.floatingImages)
        XCTAssertNil(savedImages[0].anchorCoordinateVersion)
        XCTAssertTrue(savedImages[1].isFlippedHorizontally)
        XCTAssertTrue(savedImages[1].isFlippedVertically)
        XCTAssertEqual(savedImages[1].imageData, replacement)

        let reopenedCanvas = PaginatedEditor(text: reopened.text)
        reopenedCanvas.configure(printLayout: true, settings: reopened.metadata.page,
                                 zoom: 1, viewportWidth: 900)
        reopenedCanvas.finishPagination()
        reopenedCanvas.setFloatingImages(savedImages)
        reopenedCanvas.finishPagination()
        XCTAssertEqual(try XCTUnwrap(reopenedCanvas.resolvedFloatingImage(savedImages[0])).x,
                       114, accuracy: 0.25)
        let expectedX = Double(geometry.columnOriginX(for: 1)) + 8
        XCTAssertEqual(try XCTUnwrap(reopenedCanvas.resolvedFloatingImage(savedImages[1])).x,
                       expectedX, accuracy: 0.25)

        let pdf = try XCTUnwrap(PDFDocument(data: ExportService.data(for: .pdf, document: reopened)))
        let placements = PDFImageGeometryInspection.placements(in: pdf)
        XCTAssertEqual(placements.count, 2)
        let mirroredPlacement = try XCTUnwrap(placements.first {
            abs(Double($0.bounds.minX) - expectedX) < 0.25
        }, "The ordinary PDF export must use the same second-column position as the editor.")
        var unflipped = savedImages[1]
        unflipped.flipHorizontal = false
        unflipped.flipVertical = false
        let referencePDF = try XCTUnwrap(PDFDocument(data: PDFExporter.data(
            from: reopened.text, settings: settings, floatingImages: [unflipped])))
        let referencePlacement = try XCTUnwrap(PDFImageGeometryInspection.placements(in: referencePDF).first)
        XCTAssertEqual(mirroredPlacement.bounds, referencePlacement.bounds)
        XCTAssertLessThan(mirroredPlacement.unitSquareToPDF.a * referencePlacement.unitSquareToPDF.a, 0,
                          "PDF export must mirror the picture's horizontal source axis.")
        XCTAssertLessThan(mirroredPlacement.unitSquareToPDF.d * referencePlacement.unitSquareToPDF.d, 0,
                          "PDF export must mirror the picture's vertical source axis.")

        let docx = try ExportService.data(for: .docx, document: reopened)
        let imported = try BOLDWriterDocument(fileWrapper: FileWrapper(regularFileWithContents: docx),
                                               contentType: .docx)
        let importedArt = try XCTUnwrap(imported.metadata.floatingImages?.first {
            $0.isFlippedHorizontally && $0.isFlippedVertically
        }, "The DOCX importer must recover the mirrored floating illustration.")
        XCTAssertTrue(importedArt.isFlippedHorizontally)
        XCTAssertTrue(importedArt.isFlippedVertically)
        XCTAssertEqual(importedArt.imageData, replacement)
    }
}
