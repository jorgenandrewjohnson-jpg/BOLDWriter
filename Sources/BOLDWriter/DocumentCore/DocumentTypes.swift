import AppKit
import Foundation
import UniformTypeIdentifiers

extension UTType {
    static let boldWriterDocument = UTType(exportedAs: "com.boldwriter.document", conformingTo: .package)
    static let docx = UTType(filenameExtension: "docx")!
    static let epub = UTType(filenameExtension: "epub")!
    static let boldWriterMarkdown =
        UTType(filenameExtension: "md")
        ?? UTType(
            importedAs:
                "net.daringfireball.markdown",
            conformingTo:
                .plainText
        )
}

enum WriterStyle: String, CaseIterable, Codable, Identifiable {
    case normal = "Normal"
    case noSpacing = "No Spacing"
    case title = "Title"
    case subtitle = "Subtitle"
    case heading1 = "Heading 1"
    case heading2 = "Heading 2"
    case heading3 = "Heading 3"
    case heading4 = "Heading 4"
    case heading5 = "Heading 5"
    case heading6 = "Heading 6"
    case quote = "Quote"
    case intenseQuote = "Intense Quote"
    case blockQuote = "Block Quote"
    case caption = "Caption"

    var id: String { rawValue }
    var wordStyleID: String { rawValue.replacingOccurrences(of: " ", with: "") }
    var headingLevel: Int? {
        switch self {
        case .heading1: 1
        case .heading2: 2
        case .heading3: 3
        case .heading4: 4
        case .heading5: 5
        case .heading6: 6
        default: nil
        }
    }

    var font: NSFont {
        switch self {
        case .title: .systemFont(ofSize: 30, weight: .bold)
        case .subtitle: .systemFont(ofSize: 18, weight: .regular)
        case .heading1: .systemFont(ofSize: 24, weight: .bold)
        case .heading2: .systemFont(ofSize: 20, weight: .semibold)
        case .heading3: .systemFont(ofSize: 17, weight: .semibold)
        case .heading4: .systemFont(ofSize: 15, weight: .bold)
        case .heading5: .systemFont(ofSize: 14, weight: .bold)
        case .heading6: .systemFont(ofSize: 13, weight: .bold)
        case .quote: .systemFont(ofSize: 15).withItalicTrait()
        case .intenseQuote: NSFontManager.shared.convert(.systemFont(ofSize: 15).withItalicTrait(), toHaveTrait: .boldFontMask)
        case .blockQuote: .systemFont(ofSize: 15).withItalicTrait()
        case .caption: .systemFont(ofSize: 12)
        case .noSpacing: Self.defaultFont
        case .normal: Self.defaultFont
        }
    }

    static var defaultFont: NSFont {
        let stored = UserDefaults.standard.double(forKey: "defaultFontSize")
        let size = stored.isFinite && stored >= 8 && stored <= 96 ? stored : 15
        return NSFont(name: UserDefaults.standard.string(forKey: "defaultFont") ?? "Helvetica", size: size) ?? .systemFont(ofSize: size)
    }
}

extension NSFont {
    func withItalicTrait() -> NSFont {
        NSFontManager.shared.convert(self, toHaveTrait: .italicFontMask)
    }
}

struct PageSettings: Codable, Equatable {
    enum Paper: String, Codable, CaseIterable {
        case letter = "US Letter"
        case a4 = "A4"
        case custom = "Custom"
    }

    enum HorizontalPosition: String, Codable, CaseIterable, Identifiable {
        case left = "Left"
        case center = "Center"
        case right = "Right"

        var id: String { rawValue }
    }

    enum VerticalPageAlignment: String, Codable, CaseIterable {
        case top
        case center
        case bottom
        case both
    }

    enum PageNumberFormat: String, CaseIterable, Identifiable {
        case decimal
        case upperRoman
        case lowerRoman
        case upperLetter
        case lowerLetter

        var id: String {
            rawValue
        }

        var displayName: String {
            switch self {
            case .decimal:
                return "1, 2, 3"

            case .upperRoman:
                return "I, II, III"

            case .lowerRoman:
                return "i, ii, iii"

            case .upperLetter:
                return "A, B, C"

            case .lowerLetter:
                return "a, b, c"
            }
        }
    }

    var paper: Paper = .letter
    // Portrait dimensions in points; optional for legacy native documents.
    var customPaperSize: CGSize? = nil
    var landscape = false
    var topMargin: Double = 72
    var bottomMargin: Double = 72
    var leftMargin: Double = 72
    var rightMargin: Double = 72

    // Native Word binding gutter and mirrored facing-page margins.
    // Optional storage preserves decoding compatibility with older
    // BOLD documents that predate these page-layout settings.
    var gutter: Double? = nil
    var mirrorMargins: Bool? = nil
    var gutterAtTop: Bool? = nil

    // Word document compatibility setting w:compat/w:noColumnBalance.
    // Nil preserves legacy BOLD data and Word's normal default:
    // final multi-column section content may be balanced.
    var noColumnBalance: Bool? = nil

    // Native Word section body vertical alignment (w:vAlign).
    // Nil preserves legacy BOLD decoding and behaves as Word's top alignment.
    var verticalPageAlignment: VerticalPageAlignment? = nil

    var effectiveVerticalPageAlignment: VerticalPageAlignment {
        verticalPageAlignment ?? .top
    }

    var effectiveGutter: Double {
        gutter ?? 0
    }

    var usesMirrorMargins: Bool {
        mirrorMargins ?? false
    }

    var usesGutterAtTop: Bool {
        gutterAtTop ?? false
    }

    var disablesColumnBalancing: Bool {
        noColumnBalance ?? false
    }

    // Native Word header/footer distances from the physical page edge.
    // Optional storage preserves decoding compatibility with older
    // BOLD documents. Nil keeps the historical centered-in-margin
    // placement used before these Word-specific values were modeled.
    var headerDistance: Double? = nil
    var footerDistance: Double? = nil

    var effectiveHeaderDistance: Double {
        headerDistance
            ?? topMargin / 2
    }

    var effectiveFooterDistance: Double {
        footerDistance
            ?? bottomMargin / 2
    }

    // Native Word section-column settings.
    // Optional storage preserves legacy document decoding.
    var columnCount: Int? = nil
    var columnSpacing: Double? = nil

    var effectiveColumnCount: Int {
        min(
            12,
            max(
                1,
                columnCount
                    ?? 1
            )
        )
    }

    var effectiveColumnSpacing: Double {
        min(
            144,
            max(
                0,
                columnSpacing
                    ?? 36
            )
        )
    }

    // Legacy fields stay intact so existing documents retain their behavior.
    var showsPageNumbers = true
    var footerText = "BOLD Writer"

    // Optional additions preserve decoding compatibility with documents
    // created before header/footer positioning existed.
    var headerText: String? = nil
    var headerPosition: HorizontalPosition? = nil
    var footerPosition: HorizontalPosition? = nil
    var pageNumberPosition: HorizontalPosition? = nil

    // Native Word section page-number settings.
    // Nil start means continue numbering from the preceding page.
    // Raw format tokens are retained so unsupported Word values
    // still round-trip without data loss.
    var pageNumberStart: Int? = nil
    var pageNumberFormat: String? = nil

    var suppressFirstPageHeaderFooter: Bool? = nil

    // Optional Word-compatible odd/even page furniture. Keeping these
    // optional preserves decoding compatibility with older BOLD documents.
    var differentOddEvenHeaderFooter: Bool? = nil
    var evenPageHeaderText: String? = nil
    var evenPageFooterText: String? = nil
    var evenPageFooterPosition: HorizontalPosition? = nil
    var evenPageNumberPosition: HorizontalPosition? = nil

    func resolvingEvenFooter(_ even: Bool) -> PageSettings {
        guard even else { return self }
        var resolved = self
        resolved.footerPosition = evenPageFooterPosition ?? footerPosition
        resolved.pageNumberPosition = evenPageNumberPosition ?? pageNumberPosition
        return resolved
    }

    // Native Word first-page furniture. Optional fields preserve
    // decoding compatibility with BOLD documents created before
    // distinct first-page headers and footers were supported.
    var firstPageHeaderText: String? = nil
    var firstPageFooterText: String? = nil

    var effectiveHeaderText: String {
        headerText ?? ""
    }

    var effectiveHeaderPosition: HorizontalPosition {
        headerPosition ?? .left
    }

    var effectiveFooterPosition: HorizontalPosition {
        footerPosition ?? .left
    }

    var effectivePageNumberPosition: HorizontalPosition {
        pageNumberPosition ?? .right
    }

    var effectivePageNumberFormat: PageNumberFormat {
        PageNumberFormat(
            rawValue:
                pageNumberFormat
                ?? PageNumberFormat.decimal.rawValue
        )
        ?? .decimal
    }

    func formattedPageNumber(
        _ number: Int
    ) -> String {
        let safe =
            max(
                1,
                number
            )

        switch effectivePageNumberFormat {
        case .decimal:
            return String(
                safe
            )

        case .upperRoman:
            return romanPageNumber(
                safe
            )

        case .lowerRoman:
            return romanPageNumber(
                safe
            )
            .lowercased()

        case .upperLetter:
            return letterPageNumber(
                safe
            )

        case .lowerLetter:
            return letterPageNumber(
                safe
            )
            .lowercased()
        }
    }

    private func romanPageNumber(
        _ value: Int
    ) -> String {
        guard
            value <= 3_999
        else {
            return String(
                value
            )
        }

        let values: [(Int, String)] = [
            (1000, "M"),
            (900, "CM"),
            (500, "D"),
            (400, "CD"),
            (100, "C"),
            (90, "XC"),
            (50, "L"),
            (40, "XL"),
            (10, "X"),
            (9, "IX"),
            (5, "V"),
            (4, "IV"),
            (1, "I")
        ]

        var remaining =
            value

        var result =
            ""

        for (
            amount,
            symbol
        ) in values {

            while remaining
                >= amount {

                result +=
                    symbol

                remaining -=
                    amount
            }
        }

        return result
    }

    private func letterPageNumber(
        _ value: Int
    ) -> String {
        let alphabet =
            Array(
                "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
            )

        var remaining =
            value

        var result =
            ""

        while remaining > 0 {
            remaining -= 1

            result.insert(
                alphabet[
                    remaining % 26
                ],
                at:
                    result.startIndex
            )

            remaining /=
                26
        }

        return result
    }

    var hidesHeaderFooterOnFirstPage: Bool {
        suppressFirstPageHeaderFooter ?? false
    }

    var usesDifferentOddEvenHeaderFooter: Bool {
        differentOddEvenHeaderFooter ?? false
    }

    var effectiveEvenPageHeaderText: String {
        evenPageHeaderText ?? effectiveHeaderText
    }

    var effectiveEvenPageFooterText: String {
        evenPageFooterText ?? footerText
    }

    var hasDistinctFirstPageHeaderFooter: Bool {
        firstPageHeaderText != nil
            || firstPageFooterText != nil
    }

    var effectiveFirstPageHeaderText: String {
        firstPageHeaderText ?? effectiveHeaderText
    }

    var effectiveFirstPageFooterText: String {
        firstPageFooterText ?? footerText
    }

    var usesLegacyFooterLayout: Bool {
        headerText == nil
            && headerPosition == nil
            && footerPosition == nil
            && pageNumberPosition == nil
            && headerDistance == nil
            && footerDistance == nil
            && suppressFirstPageHeaderFooter == nil
            && differentOddEvenHeaderFooter == nil
            && evenPageHeaderText == nil
            && evenPageFooterText == nil
            && firstPageHeaderText == nil
            && firstPageFooterText == nil
    }

    var pageSize: CGSize {
        let base: CGSize
        switch paper {
        case .letter: base = CGSize(width: 612, height: 792)
        case .a4: base = CGSize(width: 595.28, height: 841.89)
        case .custom: base = customPaperSize ?? CGSize(width: 612, height: 792)
        }

        return landscape
            ? CGSize(width: base.height, height: base.width)
            : base
    }
}

/// A section begins at a UTF-16 text offset and carries the page
/// configuration that applies from that point forward. The first section
/// normally begins at location zero. Keeping sections in metadata rather
/// than attributed text lets BOLD preserve native Word section structure
/// without disturbing ordinary editing or legacy documents.
struct DocumentSection: Codable, Equatable {
    enum BreakType: String, Codable, CaseIterable {
        case nextPage
        case continuous
        case nextColumn
        case evenPage
        case oddPage
    }

    var location: Int
    var page: PageSettings
    var breakType: BreakType? = nil

    var effectiveBreakType: BreakType {
        breakType ?? .nextPage
    }

    init(
        location: Int,
        page: PageSettings,
        breakType: BreakType? = nil
    ) {
        self.location = location
        self.page = page
        self.breakType = breakType
    }

    static func normalized(
        _ sections: [DocumentSection],
        textLength: Int,
        fallbackPage: PageSettings
    ) -> [DocumentSection] {
        let safeLength =
            max(
                0,
                textLength
            )

        let sorted =
            sections
                .map {
                    DocumentSection(
                        location:
                            min(
                                max(
                                    0,
                                    $0.location
                                ),
                                safeLength
                            ),
                        page:
                            $0.page,
                        breakType:
                            $0.breakType
                    )
                }
                .sorted {
                    $0.location
                        < $1.location
                }

        var result:
            [DocumentSection] = []

        for section in sorted {
            if let last =
                result.last,
               last.location
                == section.location {

                result[
                    result.count - 1
                ] =
                    section
            } else {
                result.append(
                    section
                )
            }
        }

        if result.isEmpty {
            return [
                DocumentSection(
                    location:
                        0,
                    page:
                        fallbackPage
                )
            ]
        }

        if result[0].location != 0 {
            result.insert(
                DocumentSection(
                    location:
                        0,
                    page:
                        fallbackPage
                ),
                at:
                    0
            )
        }

        return result
    }

    /// Returns normalized document sections paired with the UTF-16 text
    /// range governed by each section. A section begins at its stored
    /// location and continues up to, but not including, the next section.
    /// The final section continues through the end of the document.
    static func textRanges(
        _ sections: [DocumentSection],
        textLength: Int,
        fallbackPage: PageSettings
    ) -> [(section: DocumentSection, range: NSRange)] {
        let safeLength =
            max(
                0,
                textLength
            )

        let normalizedSections =
            normalized(
                sections,
                textLength:
                    safeLength,
                fallbackPage:
                    fallbackPage
            )

        return normalizedSections
            .enumerated()
            .map {
                index,
                section
                -> (
                    section: DocumentSection,
                    range: NSRange
                ) in

                let end =
                    index + 1
                        < normalizedSections.count
                    ? normalizedSections[index + 1]
                        .location
                    : safeLength

                return (
                    section:
                        section,
                    range:
                        NSRange(
                            location:
                                section.location,
                            length:
                                max(
                                    0,
                                    end
                                        - section.location
                                )
                        )
                )
            }
    }
}

struct StyleRun: Codable, Equatable {
    var location: Int
    var length: Int
    var style: WriterStyle
}

struct DocumentComment: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String
    var author: String = NSFullUserName()
    var location: Int
    var length: Int
    var createdAt = Date()
}

struct DocumentBookmark: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var location: Int
    var length: Int = 0

    init(id: UUID = UUID(), name: String, location: Int, length: Int = 0) {
        self.id = id; self.name = name; self.location = location; self.length = length
    }

    private enum CodingKeys: String, CodingKey { case id, name, location, length }
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decode(String.self, forKey: .name)
        location = try container.decode(Int.self, forKey: .location)
        length = try container.decodeIfPresent(Int.self, forKey: .length) ?? 0
    }
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id); try container.encode(name, forKey: .name)
        try container.encode(location, forKey: .location); try container.encode(length, forKey: .length)
    }
}

enum DocumentBookmarks {
    static func normalizedName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_")
        var value = trimmed.unicodeScalars.map { allowed.contains($0) ? String($0) : "_" }.joined()
        if value.first?.isLetter != true { value = "BOLD_" + value }
        return String(value.prefix(40))
    }
    static func normalized(_ bookmarks: [DocumentBookmark]) -> [DocumentBookmark] {
        var names = Set<String>()
        return bookmarks.map { source in
            var bookmark = source
            let base = normalizedName(source.name)
            let stem = base.isEmpty ? "Bookmark" : base
            var name = stem, suffix = 2
            while !names.insert(name.lowercased()).inserted {
                let tail = "_\(suffix)"; suffix += 1
                name = String(stem.prefix(40 - tail.count)) + tail
            }
            bookmark.name = name
            return bookmark
        }
    }
    static func validate(_ bookmarks: [DocumentBookmark], textLength: Int) throws {
        var ids = Set<UUID>(), names = Set<String>()
        for bookmark in bookmarks {
            let name = bookmark.name
            guard ids.insert(bookmark.id).inserted, !name.isEmpty, name == normalizedName(name),
                  names.insert(name.lowercased()).inserted, bookmark.location >= 0, bookmark.length >= 0,
                  bookmark.location <= textLength, bookmark.length <= textLength - bookmark.location else {
                throw WriterError.message("The document contains invalid or duplicate bookmarks.")
            }
        }
    }
}

struct NativeFieldRun: Codable, Equatable {
    var id: UUID
    var kind: WordField.Kind
    var instruction: String
    var dirtyValue: String?
    var lockedValue: String?
    var location: Int
    var length: Int
}

struct RevisionRecord: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case manual, aiSafety, autosave }
    var id = UUID()
    var date = Date()
    var name: String
    var kind: Kind
    var rtfData: Data
    var rtfdData: Data? = nil
    var documentMetadata: RevisionContentMetadata? = nil
}

struct RevisionContentMetadata: Codable, Equatable {
    var title: String
    var page: PageSettings
    var sections: [DocumentSection]? = nil
    var styles: [StyleRun]
    var comments: [DocumentComment]
    var bookmarks: [DocumentBookmark]
    var notes: String
    var footnotes: [Footnote]? = nil
    var endnotes: [Endnote]? = nil
    var tables: [TableCellRecord]? = nil
    var trackedChanges: [TrackChangeRecord]? = nil
    var fields: [NativeFieldRun]? = nil
    var citationSources: [CitationSource]? = nil
    var citationStyle: CitationStyle? = nil
    var claimEvidence: [ClaimEvidence]? = nil
}

enum WriterError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let message) = self { return message }; return nil }
}

struct NativePictureCropRun:
    Codable,
    Equatable
{
    var location: Int
    var length: Int
    var left: Int
    var top: Int
    var right: Int
    var bottom: Int
}

struct NativePictureAltTextRun: Codable, Equatable {
    var location: Int
    var length: Int
    var title: String
    var alternativeDescription: String
}

struct NativeVMLShapeRun:
    Codable,
    Equatable
{
    let shapeKind: String
    let shapeID: String?
    let style: String?
    let fillColor: String?
    let strokeColor: String?
    let strokeWeight: String?
    let textBoxInset: String?
    let location: Int
    let length: Int
}

struct NativeOpaqueDrawingRun: Codable, Equatable {
    let location: Int
    let length: Int
    let xml: String
    let isRunChild: Bool
    let id: UUID?
    let relationships: [WordOpaqueRelationship]?
    let parts: [WordOpaquePart]?
}


struct ChecklistRun: Codable, Equatable {
    var location: Int
    var length: Int
    var checked: Bool
}

struct DocumentMetadata: Codable, Equatable {
    var checklistRuns: [ChecklistRun]? = nil
    var formatVersion = 1
    var title = "Untitled"
    var page = PageSettings()

    // Optional so metadata written before section support continues to
    // decode unchanged. A nil/empty value means the global `page`
    // configuration applies to the entire manuscript.
    var sections: [DocumentSection]? = nil

    var styleRuns: [StyleRun] = []
    var manuscriptFormatting: NativeManuscriptFormatting? = nil
    // Optional to keep older native documents readable.
    var namedStyles: [NamedStyleDefinition]? = nil
    var namedStyleRuns: [NamedStyleRun]? = nil
    var fields: [NativeFieldRun]? = nil
    var pictureCrops: [NativePictureCropRun]? = nil
    var pictureAltText: [NativePictureAltTextRun]? = nil
    var vmlShapes: [NativeVMLShapeRun]? = nil
    /// Optional for native packages saved before opaque Word drawing support.
    var opaqueDrawings: [NativeOpaqueDrawingRun]? = nil
    /// Independent artwork records are absent in legacy packages and therefore
    /// do not change their decoding or inline attachment behavior.
    var floatingImages: [FloatingImage]? = nil
    var comments: [DocumentComment] = []
    var bookmarks: [DocumentBookmark] = []
    var footnotes: [Footnote]? = nil
    var endnotes: [Endnote]? = nil
    var tables: [TableCellRecord]? = nil
    var notes = ""
    var revisions: [RevisionRecord] = []

    // Optional for backward compatibility with manuscripts
    // created before Track Changes existed.
    var trackChangesEnabled: Bool? = nil
    var trackedChanges: [TrackChangeRecord]? = nil

    // Optional citation metadata keeps older native files readable.
    var citationSources: [CitationSource]? = nil
    var citationStyle: CitationStyle? = nil
    // Optional so native documents saved before claim-level evidence remain readable.
    var claimEvidence: [ClaimEvidence]? = nil

    // Optional publishing configuration keeps older native files readable.
    var publishingTOCs: [PublishingTOCSettings]? = nil
    var coverProjects: [CoverProject]? = nil
    /// Stable workspace selection restored by Cover Editor; absent in older packages.
    var activeCoverProjectID: UUID? = nil
    /// Visualization choices only; absent in documents saved before 3D Book Studio.
    var bookStudioPresentation: BookStudioPresentation? = nil
    /// Per-project local manuscript quality rules. Optional for legacy files.
    var manuscriptConsistencyRules: [BOLDConsistencyRule]? = nil
    var manuscriptLiveAuditEnabled: Bool? = nil
    /// Stable finding IDs dismissed by the author in this document.
    var ignoredManuscriptFindings: [String]? = nil
    /// Knowledge Library document IDs selected for this project's cross-document audits.
    var manuscriptAuditLibraryDocumentIDs: [UUID]? = nil

    var createdAt = Date()
    var modifiedAt = Date()
}


extension DocumentMetadata {
    /// Only complete, reasonably sized, unique lines in the changed region
    /// are candidates. Repeated boilerplate cannot establish correspondence.
    /// NSString ranges are UTF-16, and exact UTF-16 equality is checked again
    /// before accepting a match (Swift String equality is canonical).
    private static func uniqueAnchorLines(in text: NSString, from start: Int, to end: Int) -> [String: NSRange] {
        guard start < end else { return [:] }
        var unique: [String: NSRange] = [:]
        var repeated = Set<String>()
        text.enumerateSubstrings(in: NSRange(location: start, length: end - start),
                                 options: [.byLines, .substringNotRequired]) { _, line, enclosing, _ in
            guard enclosing.location >= start, NSMaxRange(enclosing) <= end,
                  line.length >= 8, enclosing.length <= 4_096 else { return }
            // A range beginning/ending inside a line is not an anchor.
            let full = text.lineRange(for: line)
            guard full == enclosing else { return }
            let value = text.substring(with: enclosing)
            guard !repeated.contains(value) else { return }
            if unique.removeValue(forKey: value) != nil {
                repeated.insert(value)
            } else {
                unique[value] = enclosing
            }
        }
        return unique
    }

    mutating func rebaseTextAnchors(
        from oldText: String,
        to newText: String
    ) {

        // Most keystrokes need no anchor work in unannotated manuscripts.
        // For annotated manuscripts, find the shared UTF-16 boundaries once
        // instead of scanning the entire book separately for each anchor type.
        guard !(floatingImages ?? []).isEmpty || sections != nil
            || !comments.isEmpty || !bookmarks.isEmpty else { return }
        let old = oldText as NSString
        let new = newText as NSString
        let oldLength = old.length
        let newLength = new.length
        let limit = min(oldLength, newLength)
        var prefix = 0
        while prefix < limit && old.character(at: prefix) == new.character(at: prefix) {
            prefix += 1
        }
        guard prefix != oldLength || prefix != newLength else { return }
        var oldEnd = oldLength
        var newEnd = newLength
        while oldEnd > prefix && newEnd > prefix
            && old.character(at: oldEnd - 1) == new.character(at: newEnd - 1) {
            oldEnd -= 1
            newEnd -= 1
        }
        let hasRangeAnchors = !comments.isEmpty || !bookmarks.isEmpty
        let oldMiddleLength = oldEnd - prefix
        let newMiddleLength = newEnd - prefix

        // Work in UTF-16 code units, not sliced Swift Strings: the common
        // prefix or suffix may end inside a surrogate pair.
        // Reuse the detailed edit script for annotations. For short changes
        // in image/section-only documents it also separates disjoint edits.
        // Use bounded line matching for very large image/section-only rewrites.
        var removals: [Int] = []
        var insertions: [Int] = []
        let detailed = hasRangeAnchors ||
            (oldMiddleLength <= 8_192 && newMiddleLength <= 8_192)
        if detailed {
            if oldMiddleLength == 0 {
                insertions = Array(0..<newMiddleLength)
            } else if newMiddleLength == 0 {
                removals = Array(0..<oldMiddleLength)
            } else {
                let oldUnits = (prefix..<oldEnd).map { old.character(at: $0) }
                let newUnits = (prefix..<newEnd).map { new.character(at: $0) }
                let difference = newUnits.difference(from: oldUnits)
                for change in difference {
                    switch change {
                    case let .remove(offset, _, _): removals.append(offset)
                    case let .insert(offset, _, _): insertions.append(offset)
                    }
                }
                removals.sort()
                insertions.sort()
            }
        }

        // Each hunk is in original and final coordinates. Equal runs between
        // hunks are not deleted simply because another edit occurred later.
        var hunks: [(oldStart: Int, oldEnd: Int, newStart: Int, newEnd: Int)] = []
        if detailed {
            var o = 0, n = 0, r = 0, i = 0
            while o < oldMiddleLength || n < newMiddleLength {
                let startO = o, startN = n
                while r < removals.count && removals[r] == o { o += 1; r += 1 }
                while i < insertions.count && insertions[i] == n { n += 1; i += 1 }
                if o != startO || n != startN {
                    hunks.append((prefix + startO, prefix + o, prefix + startN, prefix + n))
                } else {
                    let nextO = r < removals.count ? removals[r] : oldMiddleLength
                    let nextN = i < insertions.count ? insertions[i] : newMiddleLength
                    let equalCount = min(nextO - o, nextN - n)
                    // A valid CollectionDifference has equal surviving runs.
                    guard equalCount > 0 else { break }
                    o += equalCount
                    n += equalCount
                }
            }
        } else if oldMiddleLength == 0 || newMiddleLength == 0 {
            // A single insertion or deletion needs no paragraph matching.
            hunks = [(prefix, oldEnd, prefix, newEnd)]
        } else {
            // A book-wide edit can contain long unchanged passages between
            // distant replacements. Anchor unique unchanged lines first,
            // then compare only the edges of the gaps. Line scanning and
            // sorting avoid an unbounded character diff across the book.
            let oldLines = Self.uniqueAnchorLines(in: old, from: prefix, to: oldEnd)
            let newLines = Self.uniqueAnchorLines(in: new, from: prefix, to: newEnd)
            let matches = oldLines.compactMap { line, oldRange -> (NSRange, NSRange)? in
                guard let newRange = newLines[line],
                      oldRange.length == newRange.length,
                      old.substring(with: oldRange).utf16.elementsEqual(new.substring(with: newRange).utf16)
                else { return nil }
                return (oldRange, newRange)
            }.sorted { $0.0.location < $1.0.location }

            // Reordered paragraphs are ambiguous: do not guess which
            // relocated heading or illustration belongs to which section.
            var monotonic = true
            var previousNewEnd = prefix
            for (_, newRange) in matches {
                if newRange.location < previousNewEnd { monotonic = false; break }
                previousNewEnd = NSMaxRange(newRange)
            }

            func appendGap(oldStart: Int, oldEnd: Int, newStart: Int, newEnd: Int) {
                var o = oldStart, n = newStart, oe = oldEnd, ne = newEnd
                while o < oe && n < ne && old.character(at: o) == new.character(at: n) {
                    o += 1; n += 1
                }
                while oe > o && ne > n && old.character(at: oe - 1) == new.character(at: ne - 1) {
                    oe -= 1; ne -= 1
                }
                if o != oe || n != ne {
                    hunks.append((o, oe, n, ne))
                }
            }

            if monotonic && !matches.isEmpty {
                var oldCursor = prefix, newCursor = prefix
                for (oldRange, newRange) in matches {
                    appendGap(oldStart: oldCursor, oldEnd: oldRange.location,
                              newStart: newCursor, newEnd: newRange.location)
                    oldCursor = NSMaxRange(oldRange)
                    newCursor = NSMaxRange(newRange)
                }
                appendGap(oldStart: oldCursor, oldEnd: oldEnd,
                          newStart: newCursor, newEnd: newEnd)
            } else {
                hunks = [(prefix, oldEnd, prefix, newEnd)]
            }
        }

        func mappedLocation(_ location: Int, sectionBoundary: Bool) -> Int? {
            var delta = 0
            for hunk in hunks {
                if location < hunk.oldStart || (sectionBoundary && location == hunk.oldStart) {
                    return location + delta
                }
                if location < hunk.oldEnd {
                    return sectionBoundary ? hunk.newEnd : nil
                }
                delta = hunk.newEnd - hunk.oldEnd
            }
            return location + delta
        }

        if var images = floatingImages {
            for index in images.indices where images[index].anchor == .paragraph || images[index].anchor == .character {
                let location = images[index].anchorLocation
                if let mapped = mappedLocation(location, sectionBoundary: false) {
                    images[index].anchorLocation = max(0, mapped)
                } else {
                    // A removed or unresolved target falls back to the page.
                    images[index].anchor = .page
                    images[index].anchorLocation = -1
                }
            }
            floatingImages = images
        }

        if let currentSections = sections {
            let rebased = currentSections.map { section in
                let location = min(max(0, section.location), oldLength)
                return DocumentSection(
                    location: mappedLocation(location, sectionBoundary: true) ?? location,
                    page: section.page,
                    breakType: section.breakType
                )
            }
            sections = DocumentSection.normalized(rebased, textLength: newLength, fallbackPage: page)
        }

        guard
            !comments.isEmpty
                || !bookmarks.isEmpty
        else {
            return
        }

        // Normalize stale or malformed metadata before applying
        // the edit script so an old file cannot create an
        // out-of-bounds navigation target.
        for index in bookmarks.indices {
            bookmarks[index].location =
                min(
                    max(
                        0,
                        bookmarks[index]
                            .location
                    ),
                    old.length
                )
            bookmarks[index].length = min(max(0, bookmarks[index].length), old.length - bookmarks[index].location)
        }

        for index in comments.indices {
            let start =
                min(
                    max(
                        0,
                        comments[index]
                            .location
                    ),
                    old.length
                )

            let available =
                old.length - start

            let length =
                min(
                    max(
                        0,
                        comments[index]
                            .length
                    ),
                    available
                )

            comments[index].location =
                start

            comments[index].length =
                length
        }

        // CollectionDifference is applied by removing from the
        // end toward the beginning, then inserting from the
        // beginning toward the end. Rebase our anchors in the
        // same order.
        for localOffset in removals.reversed() {
            let position =
                prefix
                + localOffset

            for index in bookmarks.indices {
                if bookmarks[index].length == 0 {
                    if bookmarks[index].location > position { bookmarks[index].location -= 1 }
                } else {
                    var start = bookmarks[index].location
                    var end = start + bookmarks[index].length
                    if start > position { start -= 1 }
                    if end > position { end -= 1 }
                    bookmarks[index].location = start
                    bookmarks[index].length = max(0, end - start)
                }
            }

            for index in comments.indices {
                var start =
                    comments[index]
                        .location

                var end =
                    start
                    + comments[index]
                        .length

                if start > position {
                    start -= 1
                }

                if end > position {
                    end -= 1
                }

                comments[index]
                    .location =
                    start

                comments[index]
                    .length =
                    max(
                        0,
                        end - start
                    )
            }
        }

        for localOffset in insertions {
            let position =
                prefix
                + localOffset

            // A point bookmark has right affinity: text inserted
            // at the bookmark pushes the bookmark forward so it
            // stays with the original following content.
            for index in bookmarks.indices {
                if bookmarks[index].length == 0 {
                    if bookmarks[index].location >= position { bookmarks[index].location += 1 }
                } else {
                    var start = bookmarks[index].location
                    var end = start + bookmarks[index].length
                    if start > position { start += 1 }
                    if end >= position { end += 1 }
                    bookmarks[index].location = start
                    bookmarks[index].length = max(0, end - start)
                }
            }

            // Comment boundaries are inclusive. Insertions at
            // either edge become part of the annotated span,
            // and replacement text remains commented.
            for index in comments.indices {
                var start =
                    comments[index]
                        .location

                var end =
                    start
                    + comments[index]
                        .length

                if start > position {
                    start += 1
                }

                if end >= position {
                    end += 1
                }

                comments[index]
                    .location =
                    start

                comments[index]
                    .length =
                    max(
                        0,
                        end - start
                    )
            }
        }

        for index in bookmarks.indices {
            bookmarks[index].location =
                min(
                    max(
                        0,
                        bookmarks[index]
                            .location
                    ),
                    new.length
                )
            bookmarks[index].length = min(max(0, bookmarks[index].length), new.length - bookmarks[index].location)
        }

        for index in comments.indices {
            let start =
                min(
                    max(
                        0,
                        comments[index]
                            .location
                    ),
                    new.length
                )

            let available =
                new.length - start

            let length =
                min(
                    max(
                        0,
                        comments[index]
                            .length
                    ),
                    available
                )

            comments[index].location =
                start

            comments[index].length =
                length
        }
    }
}

struct OutlineItem: Identifiable, Equatable {
    var id: String { "\(range.location)-\(level)-\(title)" }
    var title: String
    var level: Int
    var range: NSRange
}

struct SearchResult: Identifiable, Equatable {
    var id: String { "\(range.location)-\(range.length)" }
    var range: NSRange
    var context: String
}

struct DocumentStatistics: Equatable {
    var words = 0
    var characters = 0
    var charactersWithoutSpaces = 0
    var paragraphs = 0
    var estimatedMinutes = 0
    var headings = 0
}
