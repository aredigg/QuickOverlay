// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `GoProPictures` collects what a camera recognized in each picture.
///
/// ## Purpose
///
/// These streams have a list for every picture. An empty list is important too: it tells that a
/// face has disappeared.
struct GoProPictures: GoProCollector {
  /// `kinds` tells what the lists hold.
  ///
  /// `[MeasurementKind]`. Always one.
  let kinds: [MeasurementKind]

  /// `faces` holds the faces of each picture.
  ///
  /// `SeriesBuilder<[Face]>`. Empty for other streams.
  private var faces = SeriesBuilder<[Face]>()

  /// `scenes` tells what each picture seems to show.
  ///
  /// `SeriesBuilder<[Scene: Double]>`. Empty for other streams.
  private var scenes = SeriesBuilder<[Scene: Double]>()

  /// `hues` holds the most frequent colors of each picture.
  ///
  /// `SeriesBuilder<[Hue]>`. Empty for other streams.
  private var hues = SeriesBuilder<[Hue]>()

  /// `init(_:)` starts with nothing.
  ///
  /// The result is `nil` if the stream has other content.
  ///
  /// - Parameter stream: `GPMFStream`. The first piece of the stream.
  init?(_ stream: GPMFStream) {
    switch stream.key {
    case "FACE": kinds = [.faces]
    case "SCEN": kinds = [.scenes]
    case "HUES": kinds = [.hues]
    default: return nil
    }
  }

  /// `measurements` holds what was collected.
  ///
  /// `[MeasurementKind: MeasurementValues]`. At most one.
  var measurements: [MeasurementKind: MeasurementValues] {
    var measurements: [MeasurementKind: MeasurementValues] = [:]
    measurements[.faces] = faces.series.map(MeasurementValues.faces)
    measurements[.scenes] = scenes.series.map(MeasurementValues.scenes)
    measurements[.hues] = hues.series.map(MeasurementValues.hues)
    return measurements
  }

  /// `add(_:from:at:)` adds the lists of one second.
  ///
  /// - Parameters:
  ///   - readings: `GoProReadings`. The values of all lists together.
  ///   - stream: `GPMFStream`. Tells how long each list is.
  ///   - beat: `GoProRhythm.Beat`. Tells the time of each picture.
  /// - Throws: `FileError`. `damaged` if the lists have another form than any known camera writes.
  mutating func add(
    _ readings: GoProReadings, from stream: GPMFStream, at beat: GoProRhythm.Beat
  ) throws(FileError) {
    let columns = readings.columns.map(\.values)
    let names = readings.columns.first?.texts
    let isKnown =
      switch stream.key {
      case "FACE": [5, 7, 9, 23].contains(columns.count)
      case "SCEN": columns.count == 2 && names != nil
      default: columns.count == 2
      }
    guard isKnown else { throw stream.damage() }
    var start = 0
    for (picture, count) in stream.count.rows.enumerated() {
      let time = beat.time(of: picture)
      let rows = start..<(start + count)
      start += count
      switch stream.key {
      case "FACE": faces.add(rows.compactMap { Face(columns.map(at: $0)) }, at: time)
      case "SCEN":
        let shares = rows.compactMap { row in
          names.flatMap { Scene($0[row]) }.map { ($0, columns[1][row]) }
        }
        scenes.add(Dictionary(shares) { first, _ in first }, at: time)
      default:
        hues.add(
          rows.map { row in
            Hue(angle: columns[0][row] / 255 * 2 * .pi, weight: columns[1][row] / 255)
          }, at: time)
      }
    }
  }
}

extension [[Double]] {
  /// `map(at:)` takes one reading out of all columns.
  ///
  /// - Parameter row: `Int`. The place of the reading.
  /// - Returns: `[Double]`. One value from each column.
  fileprivate func map(at row: Int) -> [Double] {
    map { $0[row] }
  }
}

extension Face {
  /// `init(_:)` reads a face.
  ///
  /// The result is `nil` if its number is damaged.
  ///
  /// - Parameter values: `[Double]`. The HERO6 writes five values, the HERO7 23, the HERO8 and
  ///   HERO9 seven, and later cameras nine.
  fileprivate init?(_ values: [Double]) {
    let isNew = values.count == 9
    let place = isNew ? 3 : 1
    guard let number = Int(exactly: values[isNew ? 2 : 0]) else { return nil }
    self.number = number
    x = values[place]
    y = values[place + 1]
    width = values[place + 2]
    height = values[place + 3]
    confidence = isNew ? values[1] / 100 : values.count == 7 ? values[5] / 100 : nil
    smile = isNew ? values[7] / 100 : values.count == 7 ? values[6] / 100 : nil
    blink = isNew ? values[8] / 100 : nil
  }
}

extension Scene {
  /// `init(_:)` reads the name that GoPro uses.
  ///
  /// - Parameter name: `String`. Four letters. The result is `nil` if it is unknown.
  fileprivate init?(_ name: String) {
    switch name {
    case "SNOW": self = .snow
    case "URBA": self = .urban
    case "INDO": self = .indoor
    case "WATR": self = .water
    case "VEGE": self = .vegetation
    case "BEAC": self = .beach
    default: return nil
    }
  }
}
