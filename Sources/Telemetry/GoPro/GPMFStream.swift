// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `GPMFStream` is what one sensor recorded in one piece of telemetry, mostly one second.
///
/// ## Purpose
///
/// A stream starts with entries that explain the readings, such as their name and scale. The
/// readings themselves are in the last entry, apart from space that is kept free. Some cameras
/// write one such entry for each picture.
struct GPMFStream: Sendable {
  /// `key` tells what was recorded.
  ///
  /// `FourCharacterCode`. The name of the entries with readings.
  let key: FourCharacterCode

  /// `entries` holds everything.
  ///
  /// `[GPMFEntry]`. In the order of the file. An explanation counts for the readings after it.
  private let entries: [GPMFEntry]

  /// `explanations` are the names of entries that never hold readings.
  ///
  /// `Set<FourCharacterCode>`. A stream that ends with one of them recorded nothing.
  private static let explanations: Set<FourCharacterCode> = [
    "DEVC", "DVID", "DVNM", "STRM", "STNM", "RMRK", "SIUN", "UNIT", "SCAL", "TYPE", "MTRX", "ORIN",
    "ORIO", "TSMP", "STMP", "STPS", "TICK", "TOCK", "TIMO", "EMPT", "TMPC", "PFRM",
  ]

  /// `device` is the name of the camera.
  ///
  /// `String?`. Some models do not write how their sensors are built in. `nil` if it has no name.
  private let device: String?

  /// `init(_:from:noting:)` finds the readings of a stream.
  ///
  /// The result is `nil` if there are none. Also if the stream is damaged, because nobody knows
  /// then which entry should have been the last one.
  ///
  /// - Parameters:
  ///   - content: `ByteView`. The content of an entry `STRM`.
  ///   - device: `String?`. The name of the camera or of another device.
  ///   - problems: `inout [FileError]`. Damage is added to it.
  init?(_ content: ByteView, from device: String?, noting problems: inout [FileError]) {
    let known = problems.count
    let entries = content.entries(noting: &problems)
    guard problems.count == known, let last = entries.last(where: { $0.key != "FREE" }),
      last.type != .entries, !Self.explanations.contains(last.key)
    else { return nil }
    key = last.key
    self.entries = entries
    self.device = device
  }

  /// `name` is what the camera calls the stream.
  ///
  /// `String?`. In English. `nil` if it has no name.
  var name: String? { explanation("STNM")?.text }

  /// `count` tells how many readings there are, and when they were made.
  ///
  /// `GPMFCount`. Packed values are not unpacked for this.
  var count: GPMFCount {
    let delay = number("TIMO") ?? 0
    return GPMFCount(
      rows: entries.filter { $0.key == key }.map(\.unpackedCount),
      total: number("TSMP").flatMap { UInt32(exactly: $0) }.map(Int.init),
      stamp: number("STMP").map { $0 / 1e6 }, delay: abs(delay) < 10 ? delay : 0)
  }

  /// `explanation(_:)` finds what explains all readings.
  ///
  /// - Parameter name: `FourCharacterCode`. The name of the explanation, such as `GPSU`.
  /// - Returns: `GPMFEntry?`. The last one. `nil` if there is none.
  func explanation(_ name: FourCharacterCode) -> GPMFEntry? {
    explanation(name, before: entries.count)
  }

  /// `number(_:)` reads an explanation that is a single number.
  ///
  /// - Parameter name: `FourCharacterCode`. The name of the explanation, such as `TSMP`.
  /// - Returns: `Double?`. `nil` if there is none, or if it is damaged.
  func number(_ name: FourCharacterCode) -> Double? {
    (try? explanation(name)?.numbers())?.first
  }

  /// `damage()` tells that the readings are not what their name promises.
  ///
  /// - Returns: `FileError`. With the place in the file.
  func damage() -> FileError {
    entries.first { $0.key == key }?.content.damage() ?? .damaged(position: 0)
  }

  /// `columns()` reads all values, with their right size, unit and axis.
  ///
  /// - Returns: `[GoProColumn]`. One column for each axis or member, with one value for each
  ///   reading.
  /// - Throws: `FileError`. `damaged` if the values do not fit to their explanations.
  func columns() throws(FileError) -> [GoProColumn] {
    var columns: [GoProColumn] = []
    for place in entries.indices where entries[place].key == key {
      let next = try self.columns(at: place)
      if columns.isEmpty {
        columns = next
      } else {
        guard next.count == columns.count else { throw entries[place].content.damage() }
        for index in next.indices { columns[index].append(next[index]) }
      }
    }
    return columns
  }

  /// `explanation(_:before:)` finds what explains some readings.
  ///
  /// - Parameters:
  ///   - name: `FourCharacterCode`. The name of the explanation, such as `SCAL`.
  ///   - place: `Int`. The place of the readings.
  /// - Returns: `GPMFEntry?`. The last one before the readings. `nil` if there is none.
  private func explanation(_ name: FourCharacterCode, before place: Int) -> GPMFEntry? {
    entries[..<place].last { $0.key == name }
  }

  /// `columns(at:)` reads the values of one entry.
  ///
  /// - Parameter place: `Int`. The place of the entry.
  /// - Returns: `[GoProColumn]`. One column for each axis or member.
  /// - Throws: `FileError`. `damaged` if the values do not fit to their explanations.
  private func columns(at place: Int) throws(FileError) -> [GoProColumn] {
    let data = try entries[place].unpacked()
    if data.type?.isText == true {
      let texts = data.size == 1 ? Array([data.text].prefix(data.count)) : data.texts
      let values = [Double](repeating: .nan, count: texts.count)
      return [GoProColumn(unit: nil, values: values, texts: texts)]
    }
    let layout = try GPMFLayout(of: data, describedBy: explanation("TYPE", before: place))
    var columns = try layout.columns(of: data)
    let count = columns.count
    if let scale = explanation("SCAL", before: place) {
      let scales = try scale.numbers()
      guard scales.count == 1 || scales.count == count, !scales.contains(0) else {
        throw scale.content.damage()
      }
      for (index, member) in layout.members.enumerated() where member.isScaled {
        let scale = scales.count == 1 ? scales[0] : scales[index]
        guard scale != 1 else { continue }
        for reading in columns[index].indices { columns[index][reading] /= scale }
      }
    }
    if data.type != .structure {
      let axes = try GPMFAxes(
        matrix: explanation("MTRX", before: place), sensor: explanation("ORIN", before: place),
        camera: explanation("ORIO", before: place),
        usual: ["ACCL", "GYRO"].contains(key) ? device.flatMap { GPMFAxes.unstated[$0] } : nil,
        count: count)
      if let axes { columns = axes.apply(to: columns) }
    }
    let units = (explanation("SIUN", before: place) ?? explanation("UNIT", before: place))?
      .units(count: count)
    var offset = 0
    return zip(layout.members, columns).enumerated().map { index, column in
      let (member, values) = column
      defer { offset += member.width }
      return GoProColumn(
        unit: units?[index], values: values,
        texts: member.isScaled ? nil : data.texts(at: offset, as: member))
    }
  }
}

extension GPMFEntry {
  /// `units(count:)` divides the content into units.
  ///
  /// - Parameter count: `Int`. How many columns there are.
  /// - Returns: `[String?]`. One for each column. `nil` for those without a unit, and for all of
  ///   them if nobody can tell which unit belongs to which column.
  fileprivate func units(count: Int) -> [String?] {
    let texts = self.count == count ? texts : self.count == 1 || size == 1 ? [text] : []
    guard let first = texts.first else { return [String?](repeating: nil, count: count) }
    let units = texts.count == count ? texts : [String](repeating: first, count: count)
    return units.map { $0.isEmpty ? nil : $0 }
  }
}
