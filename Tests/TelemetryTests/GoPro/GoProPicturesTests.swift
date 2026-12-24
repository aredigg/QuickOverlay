// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
import OverlayFoundation
import TestSupport
import Testing

@testable import Telemetry

/// `GoProPicturesTests` guards that faces, surroundings and colors belong to the right picture.
@Suite struct GoProPicturesTests {
  /// `values(_:_:)` reads a stream that lasts one second.
  ///
  /// - Parameters:
  ///   - kind: `MeasurementKind`. What the stream holds.
  ///   - entries: `[UInt8]...`. The content of the entry `STRM`.
  /// - Returns: `MeasurementValues?`. What the app finds.
  /// - Throws: `any Error`. If the video cannot be opened.
  private func values(
    _ kind: MeasurementKind, _ entries: [UInt8]...
  ) async throws -> MeasurementValues? {
    var video = TestVideo()
    video.add(
      [.gpmf("DEVC", holding: .gpmf("STRM", holding: Array(entries.joined())))], lasting: 1000,
      as: TestTrack())
    let recording = try await GoProRecording(MovieFile(MemoryFile(video.bytes)))
    let stream = try #require(recording.streams.first)
    #expect(stream.kinds == [kind])
    var problems = recording.problems
    let values = stream.measurements(noting: &problems)[kind]
    #expect(problems == [])
    return values
  }

  /// `seconds(_:)` tells when the readings were made.
  ///
  /// - Parameter series: `SampleSeries<Value>`. The readings.
  /// - Returns: `[Double]`. In seconds.
  private func seconds<Value>(_ series: SampleSeries<Value>) -> [Double] {
    series.times.moments.map { Double($0.nanoseconds) / 1e9 }
  }

  /// `facesDisappear()` fails if a face stays on the screen after the person has left, or if two
  /// faces of one picture are shown one after the other.
  @Test func facesDisappear() async throws {
    func face(_ number: UInt32, _ x: Float) -> [UInt8] {
      [UInt8].number(number) + [x, 0.25, 0.125, 0.5].flatMap { [UInt8].number($0.bitPattern) }
    }
    let found = try await values(
      .faces, .gpmf("TYPE", "Lffff"), .gpmf("FACE", "?", size: 20, face(1, 0.5)),
      .gpmf("FACE", "?", size: 20, face(1, 0.75) + face(2, 0)), .gpmf("FACE", "?", size: 20, []),
      .gpmf("FACE", "?", size: 20, face(3, 1)))
    guard case .faces(let series)? = found else {
      Issue.record("The faces were not found.")
      return
    }
    #expect(seconds(series) == [0, 0.25, 0.5, 0.75])
    #expect(series.values.map { $0.map(\.number) } == [[1], [1, 2], [], [3]])
    #expect(
      series.values[0] == [
        Face(
          number: 1, x: 0.5, y: 0.25, width: 0.125, height: 0.5, confidence: nil, smile: nil,
          blink: nil)
      ])
  }

  /// `everyModelHasItsOwnForm(_:_:expected:)` fails if the numbers of a newer or older camera are
  /// taken for something else.
  ///
  /// - Parameters:
  ///   - type: `String`. The form that the camera describes.
  ///   - content: `[UInt8]`. One face.
  ///   - expected: `Face`. What it means.
  /// - Throws: `any Error`. If the video cannot be opened.
  @Test(
    arguments: [
      (
        "Lffffff",
        [UInt8].number(UInt32(7))
          + [0.5, 0.25, 0.125, 0.5, 90, 20].flatMap { [UInt8].number(Float($0).bitPattern) },
        Face(
          number: 7, x: 0.5, y: 0.25, width: 0.125, height: 0.5, confidence: 0.9, smile: 0.2,
          blink: nil)
      ),
      (
        "Lf[22]",
        [UInt8].number(UInt32(7))
          + ([0.5, 0.25, 0.125, 0.5] + [Float](repeating: 9, count: 18))
          .flatMap { [UInt8].number($0.bitPattern) },
        Face(
          number: 7, x: 0.5, y: 0.25, width: 0.125, height: 0.5, confidence: nil, smile: nil,
          blink: nil)
      ),
      (
        "BBSSSSSBB",
        [4, 90] + [7, 1, 2, 3, 4].flatMap { [UInt8].number(UInt16($0)) } + [20, 10],
        Face(
          number: 7, x: 1, y: 2, width: 3, height: 4, confidence: 0.9, smile: 0.2, blink: 0.1)
      ),
    ] as [(String, [UInt8], Face)])
  func everyModelHasItsOwnForm(_ type: String, _ content: [UInt8], expected: Face) async throws {
    let found = try await values(
      .faces, .gpmf("TYPE", type), .gpmf("FACE", "?", size: content.count, content))
    guard case .faces(let series)? = found else {
      Issue.record("The faces were not found.")
      return
    }
    #expect(series.values == [[expected]])
  }

  /// `surroundingsHaveNames()` fails if the likelihood of one scene is shown for another one, or if
  /// a new kind of scene makes the others unusable.
  @Test func surroundingsHaveNames() async throws {
    func scenes(_ shares: [(String, Float)]) -> [UInt8] {
      let bytes = shares.flatMap { name, share in
        Array(name.utf8) + [UInt8].number(share.bitPattern)
      }
      return .gpmf("SCEN", "?", size: 8, bytes)
    }
    let found = try await values(
      .scenes, .gpmf("TYPE", "Ff"),
      scenes([
        ("SNOW", 0.125), ("URBA", 0.25), ("INDO", 0.5), ("WATR", 0.0625), ("VEGE", 1), ("BEAC", 0),
      ]), scenes([("MOON", 0.75), ("SNOW", 0.25), ("SNOW", 0.5)]))
    guard case .scenes(let series)? = found else {
      Issue.record("The scenes were not found.")
      return
    }
    #expect(
      series.values == [
        [.snow: 0.125, .urban: 0.25, .indoor: 0.5, .water: 0.0625, .vegetation: 1, .beach: 0],
        [.snow: 0.25],
      ])
    #expect(seconds(series) == [0, 0.5])
  }

  /// `numbersAreNoScenes()` fails if a list without names stops the app, or if nobody is told that
  /// it cannot be used.
  @Test func numbersAreNoScenes() async throws {
    var video = TestVideo()
    let shares = [Float(0.5), 0.25].flatMap { [UInt8].number($0.bitPattern) }
    video.add(
      [
        .gpmf(
          "DEVC",
          holding: .gpmf(
            "STRM", holding: .gpmf("TYPE", "ff") + .gpmf("SCEN", "?", size: 8, shares)))
      ], lasting: 1000, as: TestTrack())
    let recording = try await GoProRecording(MovieFile(MemoryFile(video.bytes)))
    let stream = try #require(recording.streams.first)
    var problems = recording.problems
    #expect(stream.measurements(noting: &problems).isEmpty)
    #expect(problems.count == 1)
  }

  /// `colorsStayTogether()` fails if the colors of two pictures are mixed, or if a color is not at
  /// its place in the circle.
  @Test func colorsStayTogether() async throws {
    let found = try await values(
      .hues, .gpmf("TYPE", "BB"), .gpmf("HUES", "?", size: 2, [0, 255, 85, 51]),
      .gpmf("HUES", "?", size: 2, [170, 102]))
    guard case .hues(let series)? = found else {
      Issue.record("The colors were not found.")
      return
    }
    #expect(series.values.map { $0.map(\.weight) } == [[1, 0.2], [0.4]])
    #expect(
      series.values.map { $0.map { ($0.angle * 180 / .pi).rounded() } } == [[0, 120], [240]])
  }
}
