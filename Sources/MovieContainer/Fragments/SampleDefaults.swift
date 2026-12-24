// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `SampleDefaults` holds what applies to all samples that do not say something else.
///
/// ## Purpose
///
/// A fragment only mentions what differs. This keeps files small, because every fragment repeats
/// its own description.
struct SampleDefaults {
  /// `duration` is how long a sample is.
  ///
  /// `UInt32`. In the parts of a second that the track uses.
  var duration: UInt32 = 0

  /// `size` is how many bytes a sample has.
  ///
  /// `UInt32`. Zero if the file does not tell.
  var size: UInt32 = 0

  /// `list(in:)` reads the box `mvex`, which tells what applies to each track.
  ///
  /// - Parameter boxes: `[Box]`. The content of the box. Damaged entries are left out.
  /// - Returns: `[UInt32: SampleDefaults]`. By the number of the track.
  static func list(in boxes: [Box]) -> [UInt32: SampleDefaults] {
    let entries = boxes.filter { $0.type == "trex" }.compactMap {
      try? $0.content.numbers(at: 4, count: 4, as: UInt32.self)
    }
    return Dictionary(entries.map { ($0[0], SampleDefaults(duration: $0[2], size: $0[3])) }) {
      first, _ in first
    }
  }
}
