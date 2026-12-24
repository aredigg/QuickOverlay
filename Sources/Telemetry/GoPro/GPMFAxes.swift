// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `GPMFAxes` turns the axes of a sensor into those of the camera.
///
/// ## Purpose
///
/// The sensors are built in differently in each model. Afterwards, the order is the same for all:
/// up and down, right and left, forward and back. GoPro calls these axes Z, X and Y.
struct GPMFAxes: Sendable {
  /// `rows` tells how each new axis is made.
  ///
  /// `[[Double]]`. One row for each new axis, with one factor for each axis of the sensor.
  private let rows: [[Double]]

  /// `init(matrix:sensor:camera:count:)` finds out how the axes have to be turned.
  ///
  /// The result is `nil` if nothing has to be changed. A matrix with only 0, 1 and -1 says the same
  /// as the letters, so it is only used if it holds something more exact.
  ///
  /// - Parameters:
  ///   - matrix: `GPMFEntry?`. The entry `MTRX` with the factors, row by row.
  ///   - sensor: `GPMFEntry?`. The entry `ORIN` with one letter for each axis of the sensor. A
  ///     small letter means the opposite direction.
  ///   - camera: `GPMFEntry?`. The entry `ORIO` with the letters of the new axes. HERO9 and later
  ///     do not have it, and mean `ZXY`.
  ///   - count: `Int`. How many axes there are.
  /// - Throws: `FileError`. `damaged` if the matrix has another size, or if the letters do not
  ///   fit together.
  init?(
    matrix: GPMFEntry?, sensor: GPMFEntry?, camera: GPMFEntry?, count: Int
  ) throws(FileError) {
    if let matrix {
      let factors = try matrix.numbers()
      guard count <= 8, factors.count == count * count else { throw matrix.content.damage() }
      if factors.contains(where: { ![0, 1, -1].contains($0) }) {
        rows = (0..<count).map { Array(factors[$0 * count..<($0 + 1) * count]) }
        return
      }
    }
    guard let sensor else { return nil }
    let given = Array(sensor.text)
    let wanted = Array(camera?.text ?? "ZXY")
    guard count > 1, given.count == count, wanted.count == count, given != wanted else {
      return nil
    }
    rows = wanted.map { new in
      given.map { old in
        old == new ? 1 : old.lowercased() == new.lowercased() ? -1 : 0
      }
    }
    guard rows.allSatisfy({ $0.count { $0 != 0 } == 1 }) else { throw sensor.content.damage() }
  }

  /// `apply(to:)` calculates the values of the new axes.
  ///
  /// - Parameter columns: `[[Double]]`. One column for each axis of the sensor, all equally long.
  /// - Returns: `[[Double]]`. One column for each new axis.
  func apply(to columns: [[Double]]) -> [[Double]] {
    rows.map { factors in
      var result = [Double](repeating: 0, count: columns[0].count)
      for (factor, column) in zip(factors, columns) where factor != 0 {
        for index in result.indices { result[index] += factor * column[index] }
      }
      return result
    }
  }
}
