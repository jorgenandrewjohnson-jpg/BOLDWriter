import XCTest
import PDFKit
@testable import BOLDWriter

@MainActor
final class KDPProductionPDFAcceptanceTests: XCTestCase {
    func testMeasuredHardcoverConversionPreservesArtworkAndBlocksObsoleteGeometry() throws {
        var image = CoverLayer(kind: .image, name: "Photograph", frame: CoverRect(x: 0.1, y: 0.1, width: 0.8, height: 0.8)); image.imageData = Data([1, 2, 3])
        var reference = CoverLayer(kind: .template, name: "Old 535-page template", frame: CoverRect(x: 0, y: 0, width: 1, height: 1)); reference.imageData = Data([4])
        var source = CoverProject(type: .printFullWrap, width: 19.469, height: 12.417)
        source.name = "Original"; source.trimWidth = 8.25; source.trimHeight = 11; source.backWidth = 8.25; source.spineWidth = 1.394; source.bleed = 0.125; source.layers = [image, reference]
        source.spinePageCount = 535
        let original = source
        let measured = PhysicalBookGeometry.kdpRevelation391HardcoverLayout
        let converted = try XCTUnwrap(PhysicalBookGeometry.adaptingArtworkToKDPHardcover(source, pageCount: 391, trimWidth: 5.5, trimHeight: 8.5, paperStock: .kdpWhite, measuredLayout: measured))
        XCTAssertEqual(source, original, "Conversion must leave the imported project untouched.")
        XCTAssertEqual(converted.activeKDPHardcoverLayout, measured)
        XCTAssertEqual(converted.layers[0].imageData, image.imageData)
        XCTAssertFalse(converted.layers[1].visible)
        XCTAssertNil(PhysicalBookGeometry.adaptingArtworkToKDPHardcover(source, pageCount: 377, trimWidth: 5.5, trimHeight: 8.5, paperStock: .kdpWhite, measuredLayout: measured))

        let safe = PhysicalBookDiagnostics.applyingKDPPrintMargins(to: PageSettings(customPaperSize: CGSize(width: 396, height: 612), topMargin: 18, bottomMargin: 18, leftMargin: 45, rightMargin: 18), pageCount: 391)
        let ready = PhysicalBookDiagnostics.publishingPreflight(project: converted, manuscriptPageCount: 391, pageSettings: Array(repeating: safe, count: 391))
        XCTAssertFalse(ready.errors.contains { $0.localizedCaseInsensitiveContains("margin") })
        let blocked = PhysicalBookDiagnostics.publishingPreflight(project: converted, manuscriptPageCount: 391, pageSettings: Array(repeating: PageSettings(customPaperSize: CGSize(width: 396, height: 612), topMargin: 0, bottomMargin: 0, leftMargin: 18, rightMargin: 18), count: 391))
        XCTAssertFalse(blocked.isReady)
        XCTAssertTrue(blocked.errors.contains { $0.localizedCaseInsensitiveContains("margin") })
    }

    func testKDPMinimumMarginProfileAndNonDestructiveReflow() throws {
        let sample = PhysicalBookDiagnostics.applyingKDPPrintMargins(
            to: PageSettings(customPaperSize: CGSize(width: 396, height: 612), topMargin: 0, bottomMargin: 0, leftMargin: 54, rightMargin: 54),
            pageCount: 356
        )
        XCTAssertEqual(sample.leftMargin, 54)
        XCTAssertEqual(sample.rightMargin, 54)
        XCTAssertEqual(sample.topMargin, 18)
        XCTAssertEqual(sample.bottomMargin, 36)
        XCTAssertTrue(sample.usesMirrorMargins)
        XCTAssertEqual(sample.effectiveFooterDistance, 18)
        XCTAssertTrue(PhysicalBookDiagnostics.kdpInteriorMarginIssues(pageSettings: [sample, sample], pageCount: 356).isEmpty)

        guard let input = ProcessInfo.processInfo.environment["BOLD_KDP_PRODUCTION_INPUT"] else {
            throw XCTSkip("Set BOLD_KDP_PRODUCTION_INPUT to run the real Revelation pagination acceptance.")
        }
        let session = try BookAutomationSession(input: URL(fileURLWithPath: input))
        let sourceMetadata = session.document.metadata
        var productionMetadata = sourceMetadata
        productionMetadata.page = PhysicalBookDiagnostics.applyingKDPPrintMargins(to: sourceMetadata.page, pageCount: 356)
        productionMetadata.sections = sourceMetadata.sections?.map { section in
            var updated = section
            updated.page = PhysicalBookDiagnostics.applyingKDPPrintMargins(to: section.page, pageCount: 356)
            return updated
        }
        session.document.metadata = productionMetadata
        let (pdf, bytes, settings) = try session.pagination()
        XCTAssertEqual(session.document.metadata.coverProjects, sourceMetadata.coverProjects, "Interior preparation must leave all original cover projects unchanged.")
        XCTAssertEqual(settings.first?.pageSize.width, 396)
        XCTAssertEqual(settings.first?.pageSize.height, 612)
        XCTAssertTrue(PhysicalBookDiagnostics.kdpInteriorMarginIssues(pageSettings: settings, pageCount: pdf.pageCount).isEmpty)
        if let output = ProcessInfo.processInfo.environment["BOLD_KDP_PRODUCTION_PDF"] {
            try bytes.write(to: URL(fileURLWithPath: output), options: .atomic)
        }
        if let coverDirectory = ProcessInfo.processInfo.environment["BOLD_KDP_PRODUCTION_COVERS"],
           let sourceCover = sourceMetadata.coverProjects?.first(where: { $0.type == .printFullWrap }) {
            let paperback = try XCTUnwrap(PhysicalBookGeometry.adaptingArtworkToKDPPaperback(
                sourceCover, pageCount: pdf.pageCount, trimWidth: 5.5,
                trimHeight: 8.5, paperStock: .kdpWhite
            ))
            let hardcover = try XCTUnwrap(PhysicalBookGeometry.adaptingArtworkToKDPHardcover(
                sourceCover, pageCount: pdf.pageCount, trimWidth: 5.5,
                trimHeight: 8.5, paperStock: .kdpWhite,
                measuredLayout: PhysicalBookGeometry.kdpRevelation391HardcoverLayout
            ))
            for project in [paperback, hardcover] {
                let preflight = PhysicalBookDiagnostics.publishingPreflight(
                    project: project, manuscriptPageCount: pdf.pageCount,
                    pageSettings: settings
                )
                XCTAssertTrue(preflight.errors.isEmpty, "\(project.productionBinding?.rawValue ?? "cover") errors: \(preflight.errors.joined(separator: " | "))")
                let coverData = try CoverArtwork.export(project, format: "pdf")
                let coverPDF = try XCTUnwrap(PDFDocument(data: coverData))
                XCTAssertEqual(coverPDF.pageCount, 1)
                let box = try XCTUnwrap(coverPDF.page(at: 0)).bounds(for: .mediaBox)
                XCTAssertEqual(Double(box.width / 72), project.canvasWidth, accuracy: 0.01)
                XCTAssertEqual(Double(box.height / 72), project.canvasHeight, accuracy: 0.01)
                XCTAssertTrue(coverHasArtworkInBothPanels(coverPDF, project: project), "Flattened cover PDF must preserve both original photo panels.")
                if project.productionBinding == .softcover {
                    XCTAssertGreaterThanOrEqual(project.bleed, 0.125)
                } else {
                    XCTAssertEqual(project.activeKDPHardcoverLayout?.pageCount, pdf.pageCount)
                }
                let filename = project.productionBinding == .softcover ? "Revelation Paperback KDP Cover.pdf" : "Revelation Hardcover KDP Cover.pdf"
                try coverData.write(to: URL(fileURLWithPath: coverDirectory).appendingPathComponent(filename), options: .atomic)
            }
            if let proofPath = ProcessInfo.processInfo.environment["BOLD_KDP_PRODUCTION_PROJECT"] {
                var proofMetadata = session.document.metadata
                proofMetadata.coverProjects = (proofMetadata.coverProjects ?? []) + [paperback, hardcover]
                proofMetadata.activeCoverProjectID = hardcover.id
                let wrapper = try BOLDWriterDocument.packageWrapper(text: session.document.text, metadata: proofMetadata)
                let proofURL = URL(fileURLWithPath: proofPath)
                try wrapper.write(to: proofURL, options: .atomic, originalContentsURL: nil)

                // A passing PDF export is not enough: the native project is
                // the recovery source for future edits. Reopen the exact
                // package written above and verify manuscript pagination,
                // both generated bindings, their measured spine counts, and
                // every embedded photo layer survived serialization.
                let reopened = try BOLDWriterDocument(
                    fileWrapper: FileWrapper(url: proofURL),
                    contentType: .boldWriterDocument
                )
                XCTAssertEqual(reopened.text.string, session.document.text.string)
                XCTAssertEqual(reopened.metadata.page, session.document.metadata.page)
                XCTAssertEqual(reopened.metadata.coverProjects?.count, proofMetadata.coverProjects?.count)
                let reopenedProjects = try XCTUnwrap(reopened.metadata.coverProjects)
                let reopenedIDs = Set(reopenedProjects.map(\.id))
                XCTAssertTrue(Set((sourceMetadata.coverProjects ?? []).map(\.id)).isSubset(of: reopenedIDs))
                for expected in [paperback, hardcover] {
                    let persisted = try XCTUnwrap(reopenedProjects.first(where: { $0.id == expected.id }))
                    XCTAssertEqual(persisted.spinePageCount, pdf.pageCount)
                    XCTAssertEqual(persisted.activeKDPHardcoverLayout?.pageCount, expected.activeKDPHardcoverLayout?.pageCount)
                    XCTAssertGreaterThanOrEqual(persisted.layers.filter { $0.kind == .image && $0.imageData != nil }.count, 3)
                }
            }
        }
        print("KDP_REVELATION_PRODUCTION_PAGES=\(pdf.pageCount)")
        print("KDP_REVELATION_PRODUCTION_PDF_BYTES=\(bytes.count)")
    }

    private func coverHasArtworkInBothPanels(_ document: PDFDocument, project: CoverProject) -> Bool {
        guard let page = document.page(at: 0) else { return false }
        let preview = page.thumbnail(of: CGSize(width: 1200, height: 900), for: .mediaBox)
        guard let data = preview.tiffRepresentation, let bitmap = NSBitmapImageRep(data: data) else { return false }
        func visibleSamples(xRange: ClosedRange<Double>) -> Int {
            var count = 0
            for x in stride(from: xRange.lowerBound, through: xRange.upperBound, by: 0.04) {
                for y in stride(from: 0.18, through: 0.82, by: 0.08) {
                    guard let color = bitmap.colorAt(x: Int(x * Double(bitmap.pixelsWide)), y: Int(y * Double(bitmap.pixelsHigh)))?.usingColorSpace(.deviceRGB) else { continue }
                    if color.redComponent < 0.93 || color.greenComponent < 0.93 || color.blueComponent < 0.93 { count += 1 }
                }
            }
            return count
        }
        return visibleSamples(xRange: 0.08...0.40) >= 12 && visibleSamples(xRange: 0.60...0.92) >= 12
    }
}
