// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `ItemOrder` is a way to change which items are in front of others.
///
/// ## Purpose
///
/// These are the four commands that every app for drawing has.
public enum ItemOrder: Sendable, CaseIterable {
  /// `front` is in front of all others.
  case front

  /// `forward` is in front of the next one that covers a part of the item.
  case forward

  /// `backward` is behind the next one of which the item covers a part.
  case backward

  /// `back` is behind all others.
  case back
}
