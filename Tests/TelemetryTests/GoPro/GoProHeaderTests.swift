// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
import OverlayFoundation
import TestSupport
import Testing

@testable import Telemetry

/// `GoProHeaderTests` guards that settings and marks are right, and that nothing is read that
/// identifies a camera.
@Suite struct GoProHeaderTests {
  /// `recording(_:)` opens a video without tracks.
  ///
  /// - Parameter boxes: `[UInt8]...`. What the camera wrote beside the tracks.
  /// - Returns: `GoProRecording`. What the app finds.
  /// - Throws: `any Error`. If the video cannot be opened.
  private func recording(_ boxes: [UInt8]...) async throws -> GoProRecording {
    var video = TestVideo()
    video.add([[0]], lasting: 1000, as: .pictures(width: 16, height: 16))
    video.details = .box("udta", Array(boxes.joined()))
    return try await GoProRecording(MovieFile(MemoryFile(video.bytes)))
  }

  /// `device(_:_:_:)` writes a part of the header.
  ///
  /// - Parameters:
  ///   - number: `[UInt8]`. The entry `DVID`.
  ///   - name: `String`. The name of the part.
  ///   - entries: `[UInt8]...`. Its content.
  /// - Returns: `[UInt8]`. The entry `DEVC`.
  private func device(_ number: [UInt8], _ name: String, _ entries: [UInt8]...) -> [UInt8] {
    .gpmf("DEVC", holding: number, .gpmf("DVNM", name), Array(entries.joined()))
  }

  /// `mark(_:from:to:kind:)` writes a marked moment.
  ///
  /// - Parameters:
  ///   - time: `UInt32`. In milliseconds.
  ///   - start: `UInt32`. In milliseconds.
  ///   - end: `UInt32`. In milliseconds.
  ///   - kind: `String`. Who made it. Four letters.
  /// - Returns: `[UInt8]`. One reading of `HLMT`.
  private func mark(_ time: UInt32, from start: UInt32, to end: UInt32, kind: String) -> [UInt8] {
    [time, start, end, 0, 0, 0].flatMap { [UInt8].number($0) } + Array(kind.utf8)
      + [UInt8](repeating: 0, count: 8)
  }

  /// `marks(_:)` writes all marked moments.
  ///
  /// - Parameter content: `[UInt8]`. The readings.
  /// - Returns: `[UInt8]`. The part of the header.
  private func marks(_ content: [UInt8]) -> [UInt8] {
    device(
      .gpmf("DVID", "F", size: 4, Array("HLMT".utf8)), "Highlights",
      .gpmf(
        "STRM", holding: .gpmf("TYPE", "LLLllfFff"),
        .gpmf("SCAL", "l", [Int32(1), 1, 1, 10_000_000, 10_000_000, 1, 1, 1, 1]),
        .gpmf("HLMT", "?", size: 36, content)))
  }

  /// `settings` are those of an invented camera.
  ///
  /// `[UInt8]`. As a HERO9 writes them.
  private let settings = [
    .gpmf("FMWR", "HD9.01"), .gpmf("CASN", "C0000000000001"), .gpmf("MINF", "HERO9 Black\0\0"),
    .gpmf("MUID", "L", [UInt32(7), 8]), .gpmf("DZOM", "N"), .gpmf("PTWB", "5500K"),
    .gpmf("PTCL", "FLAT"), .gpmf("PTSH", "LOW"), .gpmf("EXPT", "AUTO"),
    .gpmf("PIMX", "L", [UInt32(1600)]), .gpmf("PIMN", "L", [UInt32(100)]), .gpmf("PTEV", "-0.5"),
    .gpmf("VFOV", "L"), .gpmf("ZFOV", "f", [Float(90).bitPattern]), .gpmf("PRTN", "Y"),
    .gpmf("EISE", "Y"), .gpmf("EISA", "HS Boost"), .gpmf("AUDO", "WIND"),
    .gpmf("TZON", "s", [Int16(-480)]),
  ].flatMap { $0 as [UInt8] }

  /// `everyCameraWritesItsSettingsElsewhere(isNew:)` fails if a setting is lost or shown in the
  /// wrong unit, or if a number that identifies the camera is read.
  ///
  /// - Parameter isNew: `Bool`. `false` to write the settings in a stream, as before the HERO8.
  /// - Throws: `any Error`. If the video cannot be opened.
  @Test(arguments: [true, false])
  func everyCameraWritesItsSettingsElsewhere(isNew: Bool) async throws {
    let content = isNew ? settings : .gpmf("STRM", holding: settings)
    let name = isNew ? "Global Settings" : "Video Global Settings"
    let lens = device(
      .gpmf("DVID", "F", size: 4, Array("BACK".utf8)), "Back Lens", .gpmf("MINF", "Lens"),
      .gpmf("PTCL", "Glass"))
    let recording = try await recording(
      .box("GPMF", device(.gpmf("DVID", "L", [UInt32(1)]), name, content) + lens))
    #expect(recording.camera == "HERO9 Black" && recording.problems == [])
    #expect(
      recording.settings == [
        .firmware: .text("HD9.01"), .digitalZoom: .state(false), .whiteBalance: .text("5500K"),
        .colorProfile: .text("FLAT"), .sharpness: .text("LOW"), .exposureMode: .text("AUTO"),
        .highestSensitivity: .number(1600), .lowestSensitivity: .number(100),
        .exposureCorrection: .number(-0.5), .fieldOfView: .text("Linear"),
        .viewAngle: .number(.pi / 2), .manualControl: .state(true), .stabilization: .state(true),
        .stabilizationMode: .text("HS Boost"), .sound: .text("WIND"), .timeZone: .number(-28_800),
      ])
    #expect(Set(recording.settings.keys) == Set(SettingKind.allCases))
  }

  /// `unknownSettingsStayUnknown()` fails if the app shows an empty text, or a letter that means
  /// nothing, as if somebody had chosen it.
  @Test func unknownSettingsStayUnknown() async throws {
    let recording = try await recording(
      .box(
        "GPMF",
        device(
          .gpmf("DVID", "L", [UInt32(1)]), "Global Settings", .gpmf("EXPT", "\0\0"),
          .gpmf("EISA", "N/A"), .gpmf("EISE", "?"), .gpmf("PTEV", ""), .gpmf("MINF", "\0"),
          .gpmf("ZFOV", "f", [Float.nan.bitPattern]), .gpmf("VFOV", "X"))))
    #expect(recording.settings == [.fieldOfView: .text("X")] && recording.camera == nil)
    let round = try await self.recording(
      .box(
        "GPMF",
        device(
          .gpmf("DVID", "L", [UInt32(1)]), "Global Settings",
          .gpmf("ZFOV", "f", [Float.zero.bitPattern]))))
    #expect(round.settings.isEmpty)
  }

  /// `newSettingsAreKept()` fails if a setting of a new camera disappears, or if one that
  /// identifies the camera or the recording is among them.
  @Test func newSettingsAreKept() async throws {
    let recording = try await recording(
      .box(
        "GPMF",
        device(
          .gpmf("DVID", "L", [UInt32(1)]), "Global Settings", settings,
          .gpmf("VERS", "B", [UInt8(8), 1, 2]), .gpmf("HCTL", "Locked"), .gpmf("BROD", "\0"),
          .gpmf("SOFF", "L", [UInt32(1_234_567)]), .gpmf("EXMN", "f", [Float(0.125).bitPattern]),
          .gpmf("CINF", "B", [UInt8(1)]), .gpmf("LINF", "A"), .gpmf("CPID", "B"),
          .gpmf("PRNA", "C"), .gpmf("PRNU", "D"), .gpmf("LPID", "E"),
          .gpmf("CDAT", "J", [UInt64(1)]),
          .gpmf("PACK", "#", size: 1, [1, 2, 3, 4]))))
    #expect(
      recording.otherSettings == [
        "VERS": "8 1 2", "HCTL": "Locked", "SOFF": "1234567", "EXMN": "0.125",
      ])
  }

  /// `marksTellWhoMadeThem()` fails if a mark is at the wrong time or in the wrong order, or if one
  /// that the camera made itself is shown as made by hand.
  @Test func marksTellWhoMadeThem() async throws {
    let recording = try await recording(
      .box(
        "GPMF",
        marks(
          mark(11_113, from: 10_846, to: 11_113, kind: "AACD")
            + mark(800, from: 800, to: 800, kind: "MANL")
            + mark(20_000, from: 30_000, to: 0, kind: "MANL"))),
      .box("HMMT", [1, 5000].flatMap { [UInt8].number(UInt32($0)) }))
    let times = recording.highlights.map { mark in
      [mark.time, mark.start, mark.end].map { $0.nanoseconds / 1_000_000 }
    }
    #expect(times == [[800, 800, 800], [11_113, 10_846, 11_113], [20_000, 20_000, 20_000]])
    #expect(recording.highlights.map(\.isAutomatic) == [false, true, false])
    #expect(recording.problems == [])
  }

  /// `oldMarksAreFound(_:expected:)` fails if the marks of an old camera are lost, or if a damaged
  /// count crashes the app.
  ///
  /// - Parameters:
  ///   - numbers: `[UInt32]`. The number of marks, and their times.
  ///   - expected: `[Int64]`. The times that count. In milliseconds.
  /// - Throws: `any Error`. If the video cannot be opened.
  @Test(
    arguments: [
      ([2, 9000, 1000, 0, 0], [1000, 9000]), ([0, 0, 0], []), ([5, 1000], []), ([.max], []),
      ([], []),
    ] as [([UInt32], [Int64])])
  func oldMarksAreFound(_ numbers: [UInt32], expected: [Int64]) async throws {
    let recording = try await recording(
      .box("HMMT", numbers.flatMap { [UInt8].number($0) }), .box("GPMF", marks([])))
    #expect(recording.highlights.map { $0.time.nanoseconds / 1_000_000 } == expected)
    #expect(recording.highlights.allSatisfy { !$0.isAutomatic && $0.start == $0.end })
  }

  /// `damageIsReported()` fails if a damaged header stops the app from using the video, or if
  /// nobody is told about it.
  @Test func damageIsReported() async throws {
    let short: [UInt8] = device(
      .gpmf("DVID", "F", size: 4, Array("HLMT".utf8)), "Highlights",
      .gpmf("HLMT", "G", size: 32, [UInt8](repeating: 1, count: 32)))
    let recording = try await recording(
      .box("GPMF", short + .gpmfHeader("DEVC", "c", size: 9, count: 9)))
    #expect(recording.highlights.isEmpty && recording.problems.count == 2)
  }
}
