import AppKit
import XCTest
@testable import BOLDWriter

@MainActor
final class BookArtworkRecoveryAcceptanceTests: XCTestCase {
    func testRealTemplatePhotosAndManuscriptSurviveReopen() throws {
        guard let path = ProcessInfo.processInfo.environment["BOLD_RECOVERY_INPUTS"] else {
            throw XCTSkip("Opt in with a local proof directory containing the authorized inputs.")
        }
        let root = URL(fileURLWithPath: path)
        let original = try BookAutomationSession(input: root.appendingPathComponent("manuscript.docx"))
        let proof = try BookAutomationSession(input: root.appendingPathComponent("Validated Revelation Template Three Photo.boldwriter"))
        XCTAssertTrue(proof.document.text.string == original.document.text.string, "Manuscript text must match the original DOCX")
        let project = try XCTUnwrap(proof.document.metadata.coverProjects?.first)
        let layout = try XCTUnwrap(project.activeKDPHardcoverLayout)
        XCTAssertEqual(layout.trimWidth, 8.25, accuracy: 0.001)
        XCTAssertEqual(layout.trimHeight, 11, accuracy: 0.001)
        XCTAssertEqual(layout.pageCount, 535)
        let photos = project.layers.filter { $0.visible && $0.name.contains("photo") }
        XCTAssertEqual(photos.count, 3)
        for (label, file) in [("Front photo", "front.jpeg"), ("Spine photo", "spine.png"), ("Back photo", "back.jpeg")] {
            let layer = try XCTUnwrap(photos.first { $0.name.hasPrefix(label) })
            let bytes = try Data(contentsOf: root.appendingPathComponent(file))
            XCTAssertTrue(layer.imageData == bytes, "Embedded photo bytes must match \(label)")
        }
        let (pdf, _, _) = try proof.pagination()
        XCTAssertEqual(pdf.pageCount, 356)
        let output = root.appendingPathComponent("reopened-" + UUID().uuidString + ".boldwriter")
        try BOLDWriterDocument.packageWrapper(text: proof.document.text, metadata: proof.document.metadata)
            .write(to: output, options: .atomic, originalContentsURL: nil)
        let reopened = try BookAutomationSession(input: output)
        XCTAssertTrue(reopened.document.text.string == original.document.text.string)
        XCTAssertEqual(reopened.document.metadata.coverProjects, proof.document.metadata.coverProjects)
    }
}
