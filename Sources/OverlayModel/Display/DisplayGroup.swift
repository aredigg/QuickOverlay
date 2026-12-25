// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `DisplayGroup` is a number of elements that are placed, cut off and faded together.
///
/// ## Purpose
///
/// An item becomes one group, so it can be moved and faded without knowing about it. When a group
/// is half transparent, the video shines through, but a panel does not shine through its own text.
public struct DisplayGroup: Sendable, Equatable {
  /// `content` holds the elements.
  ///
  /// `DisplayList`. From back to front.
  public let content: DisplayList

  /// `transform` says where the group is, how it is turned, and how large it is.
  ///
  /// `DisplayTransform`. Belongs to the group or the list around this one.
  public let transform: DisplayTransform

  /// `clip` is the part of the group that can be seen.
  ///
  /// `DisplayShape?`. In places of the group itself, so it moves along. `nil` shows everything.
  public let clip: DisplayShape?

  /// `opacity` is how much the group covers what is behind it.
  ///
  /// `Double`. From 0 to 1. It counts for the group as a whole, on top of the colors.
  public let opacity: Double

  /// `init(_:transform:clip:opacity:)` creates a group.
  ///
  /// - Parameters:
  ///   - content: `DisplayList`. The elements, from back to front.
  ///   - transform: `DisplayTransform`. Where the group goes.
  ///   - clip: `DisplayShape?`. The part that can be seen, or `nil` for everything.
  ///   - opacity: `Double`. From 0 to 1. Numbers outside of that are limited to it.
  public init(
    _ content: DisplayList, transform: DisplayTransform = DisplayTransform(),
    clip: DisplayShape? = nil, opacity: Double = 1
  ) {
    self.content = content
    self.transform = transform
    self.clip = clip
    self.opacity = opacity.isNaN ? opacity : min(max(opacity, 0), 1)
  }

  /// `isVisible` tells if there is anything to draw.
  ///
  /// `Bool`. `false` if the group is empty, fully cut off or fully transparent, or lacks a number.
  var isVisible: Bool {
    !content.elements.isEmpty && transform.isVisible && clip?.isVisible != false && opacity > 0
  }
}
