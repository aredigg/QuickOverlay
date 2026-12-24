// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `GPMFPayload` is one piece of telemetry with everything that all sensors recorded in it.
///
/// ## Purpose
///
/// A recording is divided into pieces of about one second. This finds the sensors of one piece, and
/// leaves the values until somebody needs them.
struct GPMFPayload: Sendable {
  /// `Sensor` tells apart all sensors of a recording.
  ///
  /// ## Purpose
  ///
  /// Finds the same sensor again in the next piece, also if some sensors are missing there.
  struct Sensor: Hashable, Sendable {
    /// `device` is the number of the device.
    ///
    /// `UInt32`. Zero if it has none.
    let device: UInt32

    /// `key` tells what the sensor records.
    ///
    /// `FourCharacterCode`. The same as that of its stream.
    let key: FourCharacterCode

    /// `number` tells apart sensors of the same kind in the same device.
    ///
    /// `Int`. The first one is zero.
    let number: Int
  }

  /// `Part` is what one sensor recorded in this piece.
  ///
  /// ## Purpose
  ///
  /// Holds just enough to find the values again. Long recordings have several hundred thousand.
  struct Part: Sendable {
    /// `sensor` tells which sensor it was.
    ///
    /// `Sensor`. Appears only once in each piece.
    let sensor: Sensor

    /// `device` is the name of the device.
    ///
    /// `String?`. Such as "HERO9 Black". `nil` if it has none.
    let device: String?

    /// `name` is what the camera calls the stream.
    ///
    /// `String?`. `nil` if it has no name.
    let name: String?

    /// `content` holds the stream.
    ///
    /// `ByteView`. The content of the entry `STRM`.
    let content: ByteView

    /// `count` tells how many readings there are, and when they were made.
    ///
    /// `GPMFCount`. As stated by the camera.
    let count: GPMFCount
  }

  /// `parts` holds one part for each sensor.
  ///
  /// `[Part]`. In the order of the file.
  let parts: [Part]

  /// `problems` tells what is damaged.
  ///
  /// `[FileError]`. Empty if everything could be read.
  let problems: [FileError]

  /// `init(_:)` finds the sensors in a piece of telemetry.
  ///
  /// - Parameter bytes: `ByteView`. All devices, each in an entry `DEVC`.
  init(_ bytes: ByteView) {
    var problems: [FileError] = []
    var parts: [Part] = []
    var counts: [Sensor: Int] = [:]
    for device in bytes.entries(noting: &problems) where device.key == "DEVC" {
      let entries = device.content.entries(noting: &problems)
      let id = entries.first { $0.key == "DVID" }
      let number = id.flatMap { try? $0.content.number(at: 0, as: UInt32.self) } ?? 0
      let name = entries.first { $0.key == "DVNM" }?.text
      for entry in entries where entry.key == "STRM" {
        guard let stream = GPMFStream(entry.content, noting: &problems) else { continue }
        let first = Sensor(device: number, key: stream.key, number: 0)
        let same = counts[first, default: 0]
        counts[first] = same + 1
        parts.append(
          Part(
            sensor: Sensor(device: number, key: stream.key, number: same), device: name,
            name: stream.name, content: entry.content, count: stream.count))
      }
    }
    self.parts = parts
    self.problems = problems
  }

  /// `init(damagedAt:)` stands for a piece that cannot be read at all.
  ///
  /// - Parameter position: `Int`. Where it starts in the file.
  init(damagedAt position: Int) {
    parts = []
    problems = [.damaged(position: position)]
  }
}
