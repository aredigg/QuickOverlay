// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing

@testable import MovieContainer

/// `MovieDetailsTests` guards that date, camera and place are found, however a camera writes them.
@Suite struct MovieDetailsTests {
  /// `moment` is when all recordings in these tests started.
  ///
  /// `ClockTime`. 14:03:12 in UTC on 24 July 2026.
  private static let moment = ClockTime(nanoseconds: 1_784_901_792_000_000_000)

  /// `text(_:_:)` writes a text as most cameras do.
  ///
  /// - Parameters:
  ///   - type: `FourCharacterCode`. What the text is about.
  ///   - text: `String`. The text.
  /// - Returns: `[UInt8]`. A box with the length, the language and the text.
  private static func text(_ type: FourCharacterCode, _ text: String) -> [UInt8] {
    let bytes = Array(text.utf8)
    return .box(type, .number(UInt16(bytes.count)), .number(UInt16(0x15C7)), bytes)
  }

  /// `item(_:_:)` writes a text as Apple's programs do.
  ///
  /// - Parameters:
  ///   - type: `FourCharacterCode`. What the text is about, or the number of its long name.
  ///   - text: `String`. The text.
  /// - Returns: `[UInt8]`. A box that holds the box `data`.
  private static func item(_ type: FourCharacterCode, _ text: String) -> [UInt8] {
    .box(type, .box("data", .number(UInt64(1) << 32), Array(text.utf8)))
  }

  /// `keys(_:version:)` writes texts with long names, as an iPhone does.
  ///
  /// - Parameters:
  ///   - texts: `[(name: String, text: String)]`. The texts by their names.
  ///   - version: `[UInt8]`. Four zeros in files that follow the standard, and nothing in others.
  /// - Returns: `[UInt8]`. The box `meta`.
  private static func keys(
    _ texts: [(name: String, text: String)], version: [UInt8] = []
  ) -> [UInt8] {
    let names = texts.flatMap { [UInt8].box("mdta", Array($0.name.utf8)) }
    let items = texts.enumerated().flatMap {
      item(FourCharacterCode(UInt32($0.offset + 1)), $0.element.text)
    }
    let handler: [UInt8] = .table("hdlr", [0, FourCharacterCode("mdta").number, 0, 0, 0])
    let count = [UInt8].number(UInt64(texts.count))
    return .box("meta", version, handler, .box("keys", count, names), .box("ilst", items))
  }

  /// `location(name:)` writes a place as macOS does in MP4 files.
  ///
  /// - Parameter name: `[UInt8]`. What the place is called, with the end of the text.
  /// - Returns: `[UInt8]`. The box `loci` for 59.9139 degrees north and 10.7522 degrees east.
  private static func location(name: [UInt8] = [0]) -> [UInt8] {
    .box("loci", [0, 0, 0, 0, 0x55, 0xC4] + name + [0], .number(UInt64(0x000A_C090_003B_E9F5)))
  }

  /// `details(_:created:)` reads the details of a video.
  ///
  /// - Parameters:
  ///   - boxes: `[UInt8]`. What is in the index after its header.
  ///   - created: `UInt32`. The date in the header.
  /// - Returns: `MovieDetails`. What was found.
  /// - Throws: `FileError`. If the index is refused.
  private func details(_ boxes: [UInt8], created: UInt32 = 0) throws -> MovieDetails {
    let index = try MovieIndex(
      ByteView(.table("mvhd", [created, 0, 600, 0]) + boxes), fileSize: 0)
    #expect(index.problems == [])
    return MovieDetails(index.boxes)
  }

  /// `everyPlaceIsUnderstood(_:latitude:longitude:)` fails if a recording appears in another part
  /// of the world.
  ///
  /// - Parameters:
  ///   - text: `String`. A place in the form of ISO 6709.
  ///   - latitude: `Double`. In degrees.
  ///   - longitude: `Double`. In degrees.
  /// - Throws: An error if the place is not found.
  @Test(
    arguments: [
      ("+59.9139+010.7522/", 59.9139, 10.7522), ("-33.8568+151.2153+004.000/", -33.8568, 151.2153),
      ("+5954.834+01045.132/", 59.9139, 10.7522), ("+595450.04+0104507.92/", 59.9139, 10.7522),
      ("-0010.50-07828.068+2850/", -0.175, -78.4678), ("+59+010/", 59, 10),
      ("+27.9881+086.9250+8849CRSWGS_84/", 27.9881, 86.925), ("+00.0000-078.4678/", 0, -78.4678),
      ("+59.9139+010.7522", 59.9139, 10.7522),
    ])
  func everyPlaceIsUnderstood(_ text: String, latitude: Double, longitude: Double) throws {
    let place = try #require(Coordinate(iso6709: text))
    #expect(abs(place.latitude - latitude) < 1e-9 && abs(place.longitude - longitude) < 1e-9)
  }

  /// `otherTextIsNoPlace(_:)` fails if something else is taken for a place, or if it crashes the
  /// app.
  ///
  /// - Parameter text: `String`. Not a place on Earth.
  @Test(
    arguments: [
      "", "/", "+", "++/", "+59.9139/", "59.9139,10.7522", "north", "+99.0000+010.0000/",
      "+59.9139+361.0000/", "+5960.000+01045.000/", "+595460.00+0104500.00/", "+59.9139+abc/",
      "+59.91.39+010.0000/", "+00101010+010.0000/", "+59.9139+1e2/",
    ])
  func otherTextIsNoPlace(_ text: String) {
    #expect(Coordinate(iso6709: text) == nil)
  }

  /// `everyCameraTellsWhereItWas(_:)` fails if the place of a recording is lost because its maker
  /// writes it in another way.
  ///
  /// - Parameter boxes: `[UInt8]`. The same place in the way of GoPro, of an iPhone, and of macOS.
  /// - Throws: An error if the place is not found.
  @Test(
    arguments: [
      .box("udta", .box("free", [0, 0]), text("©xyz", "+59.9139+010.7522/")),
      keys([("com.apple.quicktime.location.ISO6709", "+59.9139+010.7522+023.000/")]),
      keys([("a", "b"), ("com.apple.quicktime.location.ISO6709", "+59.9139+010.7522/")]),
      keys(
        [("com.apple.quicktime.location.ISO6709", "+59.9139+010.7522/")], version: [0, 0, 0, 0]),
      .box("udta", location()), .box("udta", location(name: Array("Oslo\0".utf8))),
      .box("udta", location(name: [0xFE, 0xFF, 0x01, 0x00, 0x00, 0x4F, 0, 0])),
      .box("udta", location(name: [0xFF, 0xFE, 0x00, 0x01, 0x4F, 0x00, 0, 0])),
      .box("udta", text("©xyz", "+00.0000+000.0000/"), location()),
    ] as [[UInt8]])
  func everyCameraTellsWhereItWas(_ boxes: [UInt8]) throws {
    let place = try #require(try details(boxes).place)
    #expect(abs(place.latitude - 59.9139) < 1e-5 && abs(place.longitude - 10.7522) < 1e-5)
  }

  /// `zeroMeansUnknown(_:isKnown:)` fails if a map shows the sea south of Ghana, because the camera
  /// did not know where it was, or if a real place with one zero is lost.
  ///
  /// - Parameters:
  ///   - place: `[UInt8]`. A place in the user data of the file.
  ///   - isKnown: `Bool`. If this is a place where somebody can have been.
  /// - Throws: `FileError`. If the index is refused.
  @Test(
    arguments: [
      (text("©xyz", "+00.0000+000.0000/"), false), (text("©xyz", "+00.0000-078.4678/"), true),
      (text("©xyz", "+51.4779+000.0000/"), true),
      (.box("loci", [UInt8](repeating: 0, count: 24)), false),
    ] as [([UInt8], Bool)])
  func zeroMeansUnknown(_ place: [UInt8], isKnown: Bool) throws {
    let found = try details(.box("udta", place)).place
    #expect((found != nil) == isKnown)
  }

  /// `everyCameraTellsWhen(_:created:offset:)` fails if the date of a recording is wrong, or lost
  /// because its maker writes it in another way.
  ///
  /// - Parameters:
  ///   - boxes: `[UInt8]`. The texts in the file.
  ///   - created: `UInt32`. The date in the header.
  ///   - offset: `Duration?`. How far the clock was ahead of UTC, if the file tells.
  /// - Throws: `FileError`. If the index is refused.
  @Test(
    arguments: [
      ([], 3_867_746_592, nil), ([], 1_784_901_792, nil),
      (
        keys([("com.apple.quicktime.creationdate", "2026-07-24T16:03:12+0200")]), 5, .seconds(7200)
      ),
      (.box("udta", text("©day", "2026-07-24T14:03:12Z")), 5, .zero),
      (.box("udta", .box("date", Array("2026-07-24T16:03:12+0200".utf8))), 5, .seconds(7200)),
      (
        .box(
          "udta", .box("meta", [0, 0, 0, 0], .box("ilst", item("©day", "2026-07-24T14:03:12Z")))),
        5, .zero
      ),
      (.box("udta", text("©day", "2026")), 3_867_746_592, nil),
      (
        .box("udta", text("©day", "2026"))
          + .box("meta", .box("ilst", item("©day", "2026-07-24T14:03:12Z"))),
        5, .zero
      ),
    ] as [([UInt8], UInt32, Duration?)])
  func everyCameraTellsWhen(_ boxes: [UInt8], created: UInt32, offset: Duration?) throws {
    #expect(try details(boxes, created: created).date == StatedTime(Self.moment, offset: offset))
  }

  /// `longHeadersHaveDatesToo()` fails if the date of a recording is lost because its header has
  /// room for very long times.
  @Test func longHeadersHaveDatesToo() throws {
    let header: [UInt8] = .table("mvhd", version: 1, [0, 3_867_746_592, 0, 0, 600, 0, 0])
    let index = try MovieIndex(ByteView(header), fileSize: 0)
    #expect(MovieDetails(index.boxes).date == StatedTime(Self.moment))
  }

  /// `everyCameraHasAName(_:_:_:)` fails if a camera is not recognised, or if its maker is named
  /// twice.
  ///
  /// - Parameters:
  ///   - make: `String?`. The maker in the file.
  ///   - model: `String?`. The model in the file.
  ///   - name: `String?`. What the user should see.
  /// - Throws: `FileError`. If the index is refused.
  @Test(
    arguments: [
      ("Apple", "iPhone 16 Pro", "Apple iPhone 16 Pro"), ("Canon", "Canon EOS R5", "Canon EOS R5"),
      (nil, "HERO9 Black", "HERO9 Black"), ("Garmin", nil, "Garmin"), (nil, nil, nil),
      ("SONY", "Sony ZV-1", "Sony ZV-1"), (" Nikon ", "Z6\0", "Nikon Z6"), ("", " ", nil),
    ] as [(String?, String?, String?)])
  func everyCameraHasAName(_ make: String?, _ model: String?, _ name: String?) throws {
    let short: [UInt8] = .box(
      "udta", make.map { Self.text("©mak", $0) } ?? [], model.map { Self.text("©mod", $0) } ?? [])
    #expect(try details(short).camera == name)
    for names in [
      ("com.apple.quicktime.make", "com.apple.quicktime.model"),
      ("com.android.manufacturer", "com.android.model"),
    ] {
      let texts = [make.map { (names.0, $0) }, model.map { (names.1, $0) }].compactMap(\.self)
      #expect(try details(Self.keys(texts)).camera == name)
    }
  }

  /// `longNamesAreCut()` fails if a damaged file can fill the window, or the memory, with the name
  /// of a camera.
  @Test func longNamesAreCut() throws {
    let name = String(repeating: "a", count: 5_000)
    #expect(try details(.box("udta", Self.text("©mod", name))).camera?.count == 1_000)
  }

  /// `oddDetailsAreHarmless(_:)` fails if the app crashes, or calls a file damaged, because a
  /// camera maker writes something there that only its own programs understand.
  ///
  /// - Parameter boxes: `[UInt8]`. Something unexpected.
  /// - Throws: `FileError`. If the index is refused.
  @Test(
    arguments: [
      .box("udta", Array("NIKON 1234".utf8)), .box("udta", .box("©xyz")),
      .box("udta", .box("loci")),
      .box("udta", .box("loci", [UInt8](repeating: 0x41, count: 40))),
      .box("udta", .box("loci", [0, 0, 0, 0, 0x55, 0xC4, 0, 0, 0, 1])),
      .box("udta", .box("©xyz", [0, 99, 0, 0, 0x2B])), .box("udta", .box("©mak", [0, 0, 0, 0])),
      .box("meta"), .box("meta", .box("ilst", item("©day", "today"))),
      .box(
        "meta", .box("keys", [0, 0, 0, 0, 0xFF, 0xFF, 0xFF, 0xFF]), .box("ilst", item("©mak", ""))),
    ] as [[UInt8]])
  func oddDetailsAreHarmless(_ boxes: [UInt8]) throws {
    let details = try details(boxes)
    #expect(details.date == nil && details.camera == nil && details.place == nil)
  }

  /// `namesOutsideOfTheListAreIgnored()` fails if a text is taken for something else, or if the app
  /// crashes, because its number has no name.
  @Test func namesOutsideOfTheListAreIgnored() throws {
    let names: [UInt8] = .box("mdta", Array("com.apple.quicktime.make".utf8))
    let items = [0, 1, 2, .max].flatMap { Self.item(FourCharacterCode($0), "\($0)") }
    let boxes: [UInt8] = .box("keys", .number(UInt64(1)), names) + .box("ilst", items)
    #expect(try details(.box("meta", .table("hdlr", [0, 0, 0, 0, 0]), boxes)).camera == "1")
  }
}
