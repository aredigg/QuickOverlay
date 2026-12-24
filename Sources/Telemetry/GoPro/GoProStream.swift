// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `GoProStream` is everything that one sensor of a camera recorded.
///
/// ## Purpose
///
/// Lists what there is before the values are read. A long recording has many millions of values,
/// and most of them are never shown.
public struct GoProStream: Sendable {
  /// `device` is the name of the camera, or of a sensor that was connected to it.
  ///
  /// `String?`. Such as "HERO9 Black". `nil` if it has none.
  public let device: String?

  /// `key` tells what was recorded.
  ///
  /// `FourCharacterCode`. Such as `ACCL` for acceleration. New cameras add new ones.
  public let key: FourCharacterCode

  /// `name` is what the camera calls the stream.
  ///
  /// `String?`. In English, such as "Accelerometer". `nil` if it has no name.
  public let name: String?

  /// `parts` holds the pieces of the stream.
  ///
  /// `[ByteView]`. In the order of the recording. Never empty.
  private let parts: [ByteView]

  /// `init(_:)` joins what a sensor recorded.
  ///
  /// The result is `nil` if there is nothing.
  ///
  /// - Parameter parts: `[GPMFPayload.Part]`. All from the same sensor, in order.
  init?(_ parts: [GPMFPayload.Part]) {
    guard let first = parts.first else { return nil }
    device = first.device
    key = first.sensor.key
    name = first.name
    self.parts = parts.map(\.content)
  }

  /// `columns(noting:)` reads all values, with their right size and axis.
  ///
  /// - Parameter problems: `inout [FileError]`. Damaged pieces are added to it.
  /// - Returns: `[GoProColumn]`. One column for each axis, with one value for each reading. The
  ///   axes of motion sensors are always up and down, right and left, forward and back. Damaged
  ///   pieces are left out, and also those that have another number of axes than the first one.
  public func columns(noting problems: inout [FileError]) -> [GoProColumn] {
    var columns: [GoProColumn] = []
    for part in parts {
      do throws(FileError) {
        guard let next = try GPMFStream(part, noting: &problems)?.columns() else { continue }
        guard !columns.isEmpty else {
          columns = next
          continue
        }
        guard next.count == columns.count else { throw part.damage() }
        for index in next.indices { columns[index].values += next[index].values }
      } catch {
        problems.append(error)
      }
    }
    return columns
  }
}
