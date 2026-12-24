// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `SamplePlaces` finds where in the file each sample is.
///
/// ## Purpose
///
/// Files do not store the place of every sample. They store the places of groups, and how many
/// samples each group has.
struct SamplePlaces {
  /// `groups` holds the place of each group.
  ///
  /// `[Int]`. In bytes from the start of the file. All places after its end are replaced by the
  /// first one that does not exist, so that no sum can become too large.
  private let groups: [Int]

  /// `rules` tells how many samples the groups have.
  ///
  /// `[UInt32]`. Three numbers for each rule: the first group it applies to, counted from 1, the
  /// number of samples in a group, and their format. A rule applies until the next one starts.
  private let rules: [UInt32]

  /// `group` is the number of the next group.
  ///
  /// `Int`. Counted from 0.
  private var group = 0

  /// `rule` is where the current rule starts.
  ///
  /// `Int`. A place in the list of rules.
  private var rule = 0

  /// `left` is the number of samples that follow in the current group.
  ///
  /// `UInt32`. Zero before the first group.
  private var left: UInt32 = 0

  /// `position` is where the next sample of the current group is.
  ///
  /// `Int`. In bytes from the start of the file.
  private var position = 0

  /// `init(groups:rules:fileSize:)` reads the tables of a track.
  ///
  /// - Parameters:
  ///   - box: `Box`. The box `stco`, or `co64` for files above four gigabytes.
  ///   - table: `ByteView`. The content of the box `stsc`.
  ///   - fileSize: `Int`. The length of the file in bytes.
  /// - Throws: `FileError`. `damaged` if a table is shorter than it says, or if the rules are not
  ///   in order.
  init(groups box: Box, rules table: ByteView, fileSize: Int) throws(FileError) {
    let count = Int(try box.content.number(at: 4, as: UInt32.self))
    let places =
      box.type == "co64"
      ? try box.content.numbers(at: 8, count: count, as: UInt64.self).map { Int(clamping: $0) }
      : try box.content.numbers(at: 8, count: count, as: UInt32.self).map { Int($0) }
    groups = places.map { min($0, fileSize + 1) }
    let ruleCount = Int(try table.number(at: 4, as: UInt32.self))
    rules = try table.numbers(at: 8, count: ruleCount * 3, as: UInt32.self)
    let starts = stride(from: 0, to: rules.count, by: 3).map { [rules] in rules[$0] }
    guard starts.first ?? 1 == 1, zip(starts, starts.dropFirst()).allSatisfy(<) else {
      throw table.damage(at: 8)
    }
  }

  /// `next(size:)` finds the next sample.
  ///
  /// - Parameter size: `Int`. Its size in bytes.
  /// - Returns: `Range<Int>?`. Can end after the end of the file. `nil` if there are no more
  ///   samples.
  mutating func next(size: Int) -> Range<Int>? {
    while left == 0 {
      guard group < groups.count, rule < rules.count else { return nil }
      position = groups[group]
      group += 1
      if rule + 3 < rules.count, rules[rule + 3] <= group {
        rule += 3
      }
      left = rules[rule + 1]
    }
    left -= 1
    defer { position += size }
    return position..<position + size
  }
}
