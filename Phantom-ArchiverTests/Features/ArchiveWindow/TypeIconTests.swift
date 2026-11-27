import AppKit
import XCTest
@testable import PhantomArchiver

/// The icon the list and the path bar show for an item: a file gets a symbol for its type's family in the family's
/// colour, found through the type its name's extension declares in either case; a folder keeps the system's folder
/// icon.
@MainActor
final class TypeIconTests: XCTestCase {
    /// Each family's symbol and colour, a narrower family before a wider one that holds it: source code before text, a
    /// disk image before an archive. A name with no extension, or one no type declares, is a plain document.
    func testEachFamilyHasItsSymbolAndColor() {
        let expected: [String: TypeIcon.Kind] = [
            "IMG_2038.HEIC": .init(symbol: "photo", color: .systemBlue), "a.png": .init(symbol: "photo", color: .systemBlue),
            "IMG_2040.MOV": .init(symbol: "film", color: .systemPurple),
            "voice memo.m4a": .init(symbol: "music.note", color: .systemPink),
            "rapor.pdf": .init(symbol: "doc.richtext", color: .systemRed),
            "main.swift": .init(symbol: "chevron.left.forwardslash.chevron.right", color: .systemOrange),
            "bütçe.xlsx": .init(symbol: "tablecells", color: .systemGreen),
            "sunum.key": .init(symbol: "rectangle.on.rectangle", color: .systemOrange),
            "kurulum.dmg": .init(symbol: "externaldrive", color: .systemGray),
            "eski.zip": .init(symbol: "archivebox", color: .systemBrown), "eski.7z": .init(symbol: "archivebox", color: .systemBrown),
            "notlar.txt": .init(symbol: "doc.text", color: .secondaryLabelColor),
            "README": .init(symbol: "doc", color: .secondaryLabelColor), "x.qqqzz": .init(symbol: "doc", color: .secondaryLabelColor),
        ]
        for (name, kind) in expected.sorted(by: { $0.key < $1.key }) {
            XCTAssertEqual(TypeIcon.kind(named: name), kind, name)
        }
    }

    /// Every family's symbol is one the system has, made once as a template for the cell to tint.
    func testTheSymbolsAreTemplatesMadeOnce() {
        for kind in TypeIcon.kinds.map(\.kind) + [TypeIcon.other] {
            XCTAssertNotNil(NSImage(systemSymbolName: kind.symbol, accessibilityDescription: nil), kind.symbol)
            let image = TypeIcon.image(kind)
            XCTAssertTrue(image.isTemplate, kind.symbol)
            XCTAssertTrue(TypeIcon.image(kind) === image, "\(kind.symbol) was made again")
        }
        XCTAssertTrue(TypeIcon.icon(named: "a.TXT").image === TypeIcon.icon(named: "b.txt").image)
    }

    /// A folder keeps the system's folder icon, untinted; a file gets its family's symbol and colour.
    func testAFolderKeepsTheSystemsIcon() {
        let folder = TypeIcon.icon(for: Node(name: "DCIM", path: "DCIM", isDir: true))
        XCTAssertNil(folder.tint)
        XCTAssertFalse(folder.image.isTemplate, "a folder got a symbol")
        XCTAssertEqual(folder.image.size, NSSize(width: 16, height: 16), "the list and the path bar draw it at 16 pt")
        let file = TypeIcon.icon(for: Node(name: "a.png", path: "DCIM/a.png", isDir: false))
        XCTAssertTrue(file.image === TypeIcon.image(TypeIcon.Kind(symbol: "photo", color: .systemBlue)))
        XCTAssertEqual(file.tint, .systemBlue)
    }

    /// A name cell the list hands another item, as it does with the cells it reuses, takes that item's colour; on a
    /// selection the symbol is white, and takes the colour of the item the cell shows once the selection ends.
    func testANameCellTakesEachItemsColour() {
        let cell = NameCell()
        let view = NSImageView()
        cell.addSubview(view)
        cell.imageView = view
        cell.show(TypeIcon.icon(named: "a.png"))
        XCTAssertEqual(view.contentTintColor, .systemBlue)
        cell.show(TypeIcon.icon(named: "a.mov"))
        XCTAssertEqual(view.contentTintColor, .systemPurple)
        cell.backgroundStyle = .emphasized
        cell.show(TypeIcon.icon(named: "a.png"))
        XCTAssertNil(view.contentTintColor)
        cell.backgroundStyle = .normal
        XCTAssertEqual(view.contentTintColor, .systemBlue)
    }
}
