// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

extension GPMFEntry {
  /// `unpackedCount` is how many readings the entry has, also if it is packed.
  ///
  /// `Int`. Zero if the packing is damaged. Characters that are written one by one are one text.
  var unpackedCount: Int {
    if type?.isText == true, size == 1 { return min(count, 1) }
    guard type == .compressed else { return count }
    return (try? content.number(at: 2, as: UInt16.self)).map(Int.init) ?? 0
  }

  /// `unpacked()` gives the readings of a packed entry.
  ///
  /// GoPro writes the first reading, and then the changes of each axis. They can be rounded to
  /// steps. Values of four bytes are written as two halves of two bytes, as if they were two axes.
  ///
  /// GoPro's own reader shows a changed value too early, at the readings before the change. Its
  /// writer and the recordings of a real camera tell that these have the old value.
  ///
  /// - Returns: `GPMFEntry`. The same as if the camera had not packed it. An entry that is not
  ///   packed stays the same.
  /// - Throws: `FileError`. `damaged` if the packing does not fit to the number of readings, or if
  ///   there are more than a piece of telemetry can have. Also if a reading has three, five or more
  ///   bytes for as many axes. GoPro's writer and reader disagree about them, and no camera is
  ///   known to write them.
  func unpacked() throws(FileError) -> GPMFEntry {
    guard type == .compressed else { return self }
    let letter = Unicode.Scalar(try content.number(at: 0, as: UInt8.self))
    let size = Int(try content.number(at: 1, as: UInt8.self))
    let count = Int(try content.number(at: 2, as: UInt16.self))
    guard let type = GPMFType(rawValue: Character(letter)), type.isValue, type.width <= 4,
      count > 0, size > 0, size == 1 ? type.width == 1 : size % 2 == 0,
      size * count <= GPMFPayload.longest
    else { throw content.damage() }
    var values = try content.numbers(at: 4, count: size, as: UInt8.self)
    values += repeatElement(0, count: size * (count - 1))
    var bits = BitReader(content, at: 4 + size)
    let width = min(type.width, 2)
    for axis in stride(from: 0, to: size, by: width) {
      try unpack(&bits, axis: axis, width: width, size: size, into: &values)
    }
    return GPMFEntry(
      key: key, type: type, size: size, count: count,
      content: ByteView(values, position: content.position))
  }

  /// `unpack(_:axis:width:size:into:)` unpacks one axis of all readings.
  ///
  /// - Parameters:
  ///   - bits: `inout BitReader`. Starts at the packing of this axis. Ends at that of the next one.
  ///   - axis: `Int`. Where the value is inside of a reading. In bytes.
  ///   - width: `Int`. How many bytes the value has: 1 or 2.
  ///   - size: `Int`. How many bytes a reading has.
  ///   - values: `inout [UInt8]`. All readings. The first one is known already.
  /// - Throws: `FileError`. `damaged` if the packing does not fit to the number of readings.
  private func unpack(
    _ bits: inout BitReader, axis: Int, width: Int, size: Int, into values: inout [UInt8]
  ) throws(FileError) {
    var value =
      width == 1 ? UInt16(values[axis]) : UInt16(values[axis]) << 8 | UInt16(values[axis + 1])
    let step = try bits.take(8 * width)
    bits.align()
    var place = axis + size
    while true {
      let sign = GPMFSign.next(in: try bits.next())
      bits.skip(Int(sign.length))
      var readings = 1
      switch sign.meaning {
      case .unchanged(let number): readings = Int(number)
      case .changed(let steps): value &+= UInt16(bitPattern: steps) &* step
      case .written: value &+= try bits.take(8 * width) &* step
      case .end: readings = (values.count - place + size - 1) / size
      }
      guard place + (readings - 1) * size < values.count else { throw content.damage() }
      for _ in 0..<readings {
        if width == 2 { values[place] = UInt8(value >> 8) }
        values[place + width - 1] = UInt8(truncatingIfNeeded: value)
        place += size
      }
      if sign.meaning == .end { break }
    }
    bits.align()
  }
}
