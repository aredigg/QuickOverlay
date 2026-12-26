// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `ChapterName` is the name that a GoPro gives to one part of a long recording.
///
/// ## Purpose
///
/// `GX010141` and `GX020141` are the first two parts of recording 141. Older cameras write
/// `GOPR0141` and `GP010141` instead. Names that people have chosen are never mistaken for these.
struct ChapterName: Hashable, Sendable {
  /// `recording` is the same for all parts of a recording.
  ///
  /// `String`. The name without the number of the part. Also has what somebody has written before
  /// or after it. Always in capital letters.
  private let recording: String

  /// `chapter` is the number of the part.
  ///
  /// `Int`. The first part has 1, and 0 in older cameras.
  private let chapter: Int

  /// `next` is the name of the part that follows.
  ///
  /// `ChapterName`. There may be no such file.
  var next: ChapterName { ChapterName(recording: recording, chapter: chapter + 1) }

  /// `init(recording:chapter:)` creates a name from its two parts.
  ///
  /// - Parameters:
  ///   - recording: `String`. The name without the number of the part.
  ///   - chapter: `Int`. The number of the part.
  private init(recording: String, chapter: Int) {
    self.recording = recording
    self.chapter = chapter
  }

  /// `init(_:)` reads a name.
  ///
  /// The camera writes six digits after two letters, or some digits after `GOPR`. The first ones
  /// that fit are used.
  ///
  /// - Parameter name: `String`. The name of a file. The result is `nil` if it is not from a GoPro.
  init?(_ name: String) {
    let name = name.uppercased()
    var rest = name[...]
    while let start = rest.firstIndex(where: \.isNumber) {
      let digits = rest[start...].prefix(while: \.isNumber)
      let (before, after) = (name[..<start], name[digits.endIndex...])
      if digits.count == 6, before.dropLast().last == "G", before.last?.isLetter == true,
        let chapter = Int(digits.prefix(2))
      {
        self.init(recording: "\(before)\(digits.dropFirst(2))\(after)", chapter: chapter)
        return
      }
      if before.hasSuffix("GOPR") {
        self.init(recording: "\(before.dropLast(3))P\(digits)\(after)", chapter: 0)
        return
      }
      rest = after
    }
    return nil
  }
}
