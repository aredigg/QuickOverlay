// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import OverlayModel
import Telemetry
import Testing

@testable import OverlayInterface

/// `TimelineCurveTests` guards that the user can trust the curve to find a moment.
@Suite struct TimelineCurveTests {
  /// `speeds(_:)` are measurements of a camera, ten in each second.
  ///
  /// - Parameter values: `[Double]`. In meters per second.
  /// - Returns: `[MeasurementKind: MeasurementValues]`. Only the speed.
  /// - Throws: `any Error`. If the readings are refused.
  private func speeds(_ values: [Double]) throws -> [MeasurementKind: MeasurementValues] {
    let moments = values.indices.map { SourceTime(nanoseconds: Int64($0) * 100_000_000) }
    let series = SampleSeries(times: try #require(SampleTimes(moments)), values: values)
    return [.groundSpeed: .numbers(try #require(series))]
  }

  /// `scale(seconds:)` shows a whole recording on 500 points.
  ///
  /// - Parameter seconds: `Int64`. How long it is.
  /// - Returns: `TimelineScale`. With ten pictures in each second.
  private func scale(seconds: Int64) -> TimelineScale {
    TimelineScale(
      length: VideoTime(nanoseconds: seconds * 1_000_000_000), pictures: Int(seconds) * 10,
      width: 500)
  }

  /// `aShortPeakIsAlwaysSeen(zoom:)` fails if a peak of a tenth of a second disappears in a
  /// recording of an hour, or if it is at the wrong place.
  ///
  /// - Parameter zoom: `Double`. How far the user has zoomed in.
  /// - Throws: `any Error`. If the readings are refused.
  @Test(arguments: [1, 7, 300, 1e9]) func aShortPeakIsAlwaysSeen(zoom: Double) throws {
    var values = [Double](repeating: 4, count: 36_000)
    values[20_000] = 6
    let curve = try #require(TimelineCurve(of: .speed, in: try speeds(values)))
    var scale = scale(seconds: 3600)
    let peak = VideoTime(nanoseconds: 2_000_000_000_000)
    scale.zoom(by: zoom, around: scale.place(of: peak))
    let heights = curve.columns(for: scale).compactMap { $0?.upperBound }
    let top = try #require(heights.indices.max { heights[$0] < heights[$1] })
    #expect(heights.count == 500 && abs(Double(top) - scale.place(of: peak)) <= 1)
    #expect(heights[top] > 1.4 * (curve.columns(for: scale)[0]?.lowerBound ?? 1))
  }

  /// `missingValuesLeaveAGap()` fails if the curve claims a speed where there was no reception.
  ///
  /// - Throws: `any Error`. If the readings are refused.
  @Test func missingValuesLeaveAGap() throws {
    let values = (0..<1000).map { (300..<600).contains($0) ? Double.nan : 5 }
    let curve = try #require(TimelineCurve(of: .speed, in: try speeds(values)))
    let columns = curve.columns(for: scale(seconds: 100))
    #expect(columns[152..<298].allSatisfy { $0 == nil })
    #expect(
      columns[0..<148].allSatisfy { $0 != nil } && columns[302..<499].allSatisfy { $0 != nil })
    #expect(TimelineCurve(of: .speed, in: try speeds([.nan, .nan])) == nil)
    #expect(TimelineCurve(of: .height, in: try speeds([1, 2])) == nil)
  }

  /// `aMistakeDoesNotMakeTheCurveFlat()` fails if one impossible speed makes everything else look
  /// like standing still, or if the curve leaves its row.
  ///
  /// - Throws: `any Error`. If the readings are refused.
  @Test func aMistakeDoesNotMakeTheCurveFlat() throws {
    var values = (0..<1000).map { Double($0 % 10) }
    values[500] = 900
    let dilution = values.map { $0 == 900 ? 20.0 : 1 }
    var measured = try speeds(values)
    measured[.dilution] = try speeds(dilution)[.groundSpeed]
    let curve = try #require(TimelineCurve(of: .speed, in: measured))
    let columns = curve.columns(for: scale(seconds: 100)).compactMap(\.self)
    #expect(columns.allSatisfy { $0.lowerBound >= 0 && $0.upperBound <= 1 })
    #expect(columns.count { $0.upperBound > 0.5 } > 50)
  }
}
