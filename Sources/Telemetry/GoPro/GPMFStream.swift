// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `GPMFStream` is what one sensor recorded in one piece of telemetry, mostly one second.
///
/// ## Purpose
///
/// A stream starts with entries that explain the readings, such as their name. The readings
/// themselves are in the last entry, apart from space that is kept free. Some cameras write one
/// such entry for each picture.
struct GPMFStream: Sendable {
  /// `key` tells what was recorded.
  ///
  /// `FourCharacterCode`. The name of the entries with readings.
  let key: FourCharacterCode

  /// `name` is what the camera calls the stream.
  ///
  /// `String?`. In English. `nil` if it has no name.
  let name: String?

  /// `readings` are the entries with readings, and the descriptions that belong to them.
  ///
  /// `[(data: GPMFEntry, description: GPMFEntry?)]`. Never empty.
  private let readings: [(data: GPMFEntry, description: GPMFEntry?)]

  /// `explanations` are the names of entries that never hold readings.
  ///
  /// `Set<FourCharacterCode>`. A stream that ends with one of them recorded nothing.
  private static let explanations: Set<FourCharacterCode> = [
    "DEVC", "DVID", "DVNM", "STRM", "STNM", "RMRK", "SIUN", "UNIT", "SCAL", "TYPE", "MTRX", "ORIN",
    "ORIO", "TSMP", "STMP", "STPS", "TICK", "TOCK", "TIMO", "EMPT", "TMPC", "PFRM",
  ]

  /// `init(_:noting:)` finds the readings of a stream.
  ///
  /// The result is `nil` if there are none. Also if the stream is damaged, because nobody knows
  /// then which entry should have been the last one.
  ///
  /// - Parameters:
  ///   - content: `ByteView`. The content of an entry `STRM`.
  ///   - problems: `inout [FileError]`. Damage is added to it.
  init?(_ content: ByteView, noting problems: inout [FileError]) {
    let known = problems.count
    let entries = content.entries(noting: &problems)
    guard problems.count == known, let last = entries.last(where: { $0.key != "FREE" }),
      last.type != .entries,
      !Self.explanations.contains(last.key)
    else { return nil }
    var description: GPMFEntry?
    var name: String?
    var readings: [(data: GPMFEntry, description: GPMFEntry?)] = []
    for entry in entries {
      switch entry.key {
      case last.key: readings.append((entry, description))
      case "TYPE": description = entry
      case "STNM": name = entry.text
      default: break
      }
    }
    key = last.key
    self.name = name
    self.readings = readings
  }

  /// `columns()` reads all values.
  ///
  /// - Returns: `[[Double]]`. One column for each axis or member, with one value for each reading.
  /// - Throws: `FileError`. `damaged` if the values do not fit to their description.
  func columns() throws(FileError) -> [[Double]] {
    var columns: [[Double]] = []
    for (data, description) in readings {
      let unpacked = try data.unpacked()
      let next = try GPMFLayout(of: unpacked, describedBy: description).columns(of: unpacked)
      if columns.isEmpty {
        columns = next
      } else {
        guard next.count == columns.count else { throw data.content.damage() }
        for index in next.indices { columns[index] += next[index] }
      }
    }
    return columns
  }
}
