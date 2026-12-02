import AppKit
import Foundation
import PDFKit
import XCTest
@testable import BOLDWriter

/// Opt-in artifact builder for native-GUI stress acceptance. Uses a disposable
/// copy of the actual Revelation manuscript and its full rich-text/cover data,
/// changing only the trim to a compact 3.5 × 5 inch edition so the real
/// paginator produces a roughly 1,000-page book from the original 207k words.
@MainActor
final class RealisticManuscriptStressAcceptanceTests: XCTestCase {
    func testBuildRealisticCompactRevelationStressProject() throws {
        guard let sourcePath = ProcessInfo.processInfo.environment["BOLD_REALISTIC_STRESS_SOURCE"],
              let outputPath = ProcessInfo.processInfo.environment["BOLD_REALISTIC_STRESS_PROJECT"],
              let pdfPath = ProcessInfo.processInfo.environment["BOLD_REALISTIC_STRESS_PDF"] else {
            throw XCTSkip("Set BOLD_REALISTIC_STRESS_SOURCE, BOLD_REALISTIC_STRESS_PROJECT, and BOLD_REALISTIC_STRESS_PDF to build disposable GUI stress artifacts.")
        }
        let source = URL(fileURLWithPath: sourcePath).standardizedFileURL
        let output = URL(fileURLWithPath: outputPath).standardizedFileURL
        let pdfURL = URL(fileURLWithPath: pdfPath).standardizedFileURL
        XCTAssertTrue(source.path.hasSuffix(".boldwriter"))
        XCTAssertNotEqual(source, output)
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path), "Output must be new and disposable")
        XCTAssertFalse(FileManager.default.fileExists(atPath: pdfURL.path), "PDF output must be new and disposable")

        let document = try BOLDWriterDocument(fileWrapper: FileWrapper(url: source), contentType: .boldWriterDocument)
        let originalWords = DocumentAnalysis.statistics(for: document.text.string).words
        XCTAssertGreaterThan(originalWords, 200_000)
        var settings = document.metadata.page
        settings.paper = .custom
        settings.customPaperSize = CGSize(width: 252, height: 360) // 3.5 × 5 inches
        settings.landscape = false
        settings.leftMargin = 27
        settings.rightMargin = 27
        settings.topMargin = 20
        settings.bottomMargin = 24
        settings.gutter = 0
        settings.mirrorMargins = true
        document.metadata.page = settings
        document.metadata.sections = nil
        document.metadata.title = "Revelation — Compact 1,000-page Stress Acceptance"

        let enriched = NSMutableAttributedString(attributedString: document.text)
        let appendixStart = enriched.length
        enriched.append(NSAttributedString(string: "\n\nSTRESS ACCEPTANCE APPENDIX\n", attributes: [
            .font: NSFont.boldSystemFont(ofSize: 14),
            .boldWriterStyle: WriterStyle.heading1.rawValue
        ]))
        enriched.append(NSAttributedString(string: "This appendix carries structured publishing content for the large-document GUI run. The source Revelation text, bookmarks, fields, and cover projects remain present.\n"))
        enriched.append(Footnotes.marker(Footnote(text: "A representative footnote survives native package serialization and PDF layout.", location: 0, length: 1), number: 1))
        enriched.append(NSAttributedString(string: " Footnote marker. "))
        enriched.append(Endnotes.marker(Endnote(text: "A representative endnote survives native package serialization and PDF layout.", location: 0, length: 1), number: 1))
        enriched.append(NSAttributedString(string: " Endnote marker.\n"))

        var table = try WriterTable(rows: 3, columns: 3)
        table.header = true
        for row in 0..<3 {
            for column in 0..<3 {
                table.cells[row][column] = NSAttributedString(
                    string: row == 0 ? ["Book", "Edition", "Page count"][column] : ["Revelation", "Compact", "(990 + row)"][column],
                    attributes: [.font: row == 0 ? NSFont.boldSystemFont(ofSize: 9) : NSFont.systemFont(ofSize: 9)]
                )
            }
        }
        enriched.append(try Tables.rendered(table))
        enriched.append(NSAttributedString(string: "\n\n"))
        if let imageData = document.metadata.coverProjects?.lazy.flatMap(\.layers).compactMap(\.imageData).first {
            let attachment = try XCTUnwrap(DOCXImages.attachment(
                data: imageData,
                name: "Original Revelation photograph.png",
                size: NSSize(width: 180, height: 110)
            ))
            enriched.append(NSAttributedString(attachment: attachment))
            enriched.append(NSAttributedString(string: "\nEmbedded original photograph in disposable stress copy.\n"))
        }
        let bookmarkLocation = enriched.length
        enriched.append(NSAttributedString(string: "Cross-reference target in the appendix.\n"))
        document.metadata.bookmarks.append(DocumentBookmark(name: "StressAppendix", location: bookmarkLocation, length: 0))
        let reference = NSAttributedString(string: "Jump to the stress appendix bookmark.\n", attributes: [.link: URL(string: "#StressAppendix")!])
        enriched.insert(reference, at: appendixStart)
        document.metadata.sections = [
            DocumentSection(location: 0, page: settings, breakType: .nextPage),
            DocumentSection(location: appendixStart, page: settings, breakType: .nextPage)
        ]
        document.text = enriched
        let enrichedWords = DocumentAnalysis.statistics(for: enriched.string).words

        let started = Date()
        let pdfData = try PDFExporter.data(from: document.text, settings: settings, sections: nil)
        let elapsed = Date().timeIntervalSince(started)
        let pdf = try XCTUnwrap(PDFDocument(data: pdfData))
        XCTAssertGreaterThanOrEqual(pdf.pageCount, 850, "The fixture must stress hundreds of real paginator pages")
        XCTAssertLessThanOrEqual(pdf.pageCount, 1_200, "Unexpectedly small trim or page-count explosion")
        try pdfData.write(to: pdfURL, options: .atomic)
        try BOLDWriterDocument.packageWrapper(text: document.text, metadata: document.metadata)
            .write(to: output, options: .atomic, originalContentsURL: nil)

        let reopened = try BOLDWriterDocument(fileWrapper: FileWrapper(url: output), contentType: .boldWriterDocument)
        XCTAssertEqual(DocumentAnalysis.statistics(for: reopened.text.string).words, enrichedWords)
        XCTAssertEqual(reopened.text.string, enriched.string)
        XCTAssertEqual(reopened.metadata.page.pageSize.width, 252, accuracy: 0.01)
        XCTAssertEqual(reopened.metadata.page.pageSize.height, 360, accuracy: 0.01)
        XCTAssertEqual(reopened.metadata.coverProjects?.count, document.metadata.coverProjects?.count)
        XCTAssertEqual(try Footnotes.records(in: reopened.text).count, 1)
        XCTAssertEqual(try Endnotes.records(in: reopened.text).count, 1)
        XCTAssertEqual(try Tables.records(in: reopened.text).count, 9)
        XCTAssertEqual(reopened.metadata.sections?.count, 2)
        let reopenedPDFData = try PDFExporter.data(from: reopened.text, settings: reopened.metadata.page, sections: reopened.metadata.sections)
        let reopenedPDF = try XCTUnwrap(PDFDocument(data: reopenedPDFData))
        XCTAssertEqual(reopenedPDF.pageCount, pdf.pageCount, "Pagination must match after native save/reopen")

        let report: [String: Any] = [
            "source": source.path,
            "project": output.path,
            "pdf": pdfURL.path,
            "trimPoints": [252, 360],
            "words": originalWords,
            "wordsAfterStressElements": enrichedWords,
            "characters": document.text.length,
            "actualProductionPDFPages": pdf.pageCount,
            "coverProjectCount": document.metadata.coverProjects?.count ?? 0,
            "bookmarks": reopened.metadata.bookmarks.count,
            "footnotes": try Footnotes.records(in: reopened.text).count,
            "endnotes": try Endnotes.records(in: reopened.text).count,
            "tableCells": try Tables.records(in: reopened.text).count,
            "sections": reopened.metadata.sections?.count ?? 0,
            "pdfBytes": pdfData.count,
            "paginationExportSeconds": elapsed,
            "reopenedPaginationPageCount": reopenedPDF.pageCount,
            "machine": ProcessInfo.processInfo.hostName,
            "os": ProcessInfo.processInfo.operatingSystemVersionString,
            "fixture": "disposable actual Revelation manuscript copy; original source is never written"
        ]
        let reportURL = pdfURL.deletingLastPathComponent().appendingPathComponent("realistic-stress-fixture.json")
        let reportData = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        try reportData.write(to: reportURL, options: .atomic)
        print("BOLD_REALISTIC_STRESS_FIXTURE=" + String(decoding: reportData, as: UTF8.self))
    }
}
