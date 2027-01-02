// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `Fact` is one line of a field beside the video.
///
/// ## Purpose
///
/// Holds together a name, what belongs to it, and what should be known about that.
struct Fact: Hashable {
  /// `name` tells what it is about.
  ///
  /// `String`. Such as "Camera".
  let name: String

  /// `value` is the fact.
  ///
  /// `String`. Such as "HERO9 Black".
  let value: String

  /// `note` stands below in small letters.
  ///
  /// `String?`. `nil` for most facts.
  var note: String?
}
