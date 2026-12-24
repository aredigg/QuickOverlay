// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `GPMFLayout` tells which values one reading consists of.
///
/// ## Purpose
///
/// Most sensors write the same kind of number for every axis. Others mix different kinds, for
/// example a number for a face, and decimal numbers for its place. Both are turned into columns
/// here: all values of the first axis, then all values of the second one, and so on.
struct GPMFLayout: Sendable {
  /// `members` are the values of one reading, in the order of the file.
  ///
  /// `[GPMFType]`. Together they are exactly as long as a reading.
  let members: [GPMFType]

  /// `init(of:describedBy:)` finds out how the readings of an entry are built.
  ///
  /// - Parameters:
  ///   - entry: `GPMFEntry`. Holds the readings. They must not be packed.
  ///   - description: `GPMFEntry?`. The entry `TYPE` with one letter for each value. Only needed if
  ///     there are different kinds.
  /// - Throws: `FileError`. `damaged` if there is no description, or if it does not fit.
  init(of entry: GPMFEntry, describedBy description: GPMFEntry?) throws(FileError) {
    if entry.type == .structure, let description {
      members = try Self.members(in: description, size: entry.size)
    } else if let type = entry.type, type.isValue, entry.size > 0, entry.size % type.width == 0 {
      members = [GPMFType](repeating: type, count: entry.size / type.width)
    } else {
      throw entry.content.damage()
    }
  }

  /// `columns(of:)` reads all readings of an entry.
  ///
  /// - Parameter entry: `GPMFEntry`. Must be built like this layout.
  /// - Returns: `[[Double]]`. One column for each member, with one value for each reading. A member
  ///   that is no number gives `Double.nan`.
  /// - Throws: `FileError`. `damaged` if the readings are shorter than this layout.
  func columns(of entry: GPMFEntry) throws(FileError) -> [[Double]] {
    var offset = 0
    return try members.map { (member) throws(FileError) in
      defer { offset += member.width }
      return try member.numbers(in: entry.content, at: offset, step: entry.size, count: entry.count)
    }
  }

  /// `members(in:size:)` reads a description.
  ///
  /// - Parameters:
  ///   - description: `GPMFEntry`. Its text has one letter for each value. A number in brackets
  ///     repeats the letter before it, such as `f[8]L` for eight decimal numbers and a whole one.
  ///   - size: `Int`. How many bytes a reading has.
  /// - Returns: `[GPMFType]`. All members, with repeated ones listed several times.
  /// - Throws: `FileError`. `damaged` if something in the text is unclear, or if the members have
  ///   another size.
  private static func members(
    in description: GPMFEntry, size: Int
  ) throws(FileError) -> [GPMFType] {
    let damage = description.content.damage()
    var members: [GPMFType] = []
    var rest = size
    var letters = description.text[...]
    while let letter = letters.popFirst() {
      guard let type = GPMFType(rawValue: letter), type.isValue else { throw damage }
      var count = 1
      if letters.first == "[" {
        let digits = letters.dropFirst().prefix { $0 != "]" }
        guard digits.endIndex < letters.endIndex, digits.allSatisfy(\.isNumber),
          let number = Int(digits), number > 0
        else { throw damage }
        count = number
        letters = letters[digits.endIndex...].dropFirst()
      }
      guard count <= rest / type.width else { throw damage }
      members += repeatElement(type, count: count)
      rest -= count * type.width
    }
    guard rest == 0, !members.isEmpty else { throw damage }
    return members
  }
}
