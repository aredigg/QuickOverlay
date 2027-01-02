// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
import OverlayModel

/// `ItemCommand` is something that can be done with items on the video.
///
/// ## Purpose
///
/// The menu bar and the menu that opens at the mouse offer the same commands, with the same names.
public enum ItemCommand: Sendable, CaseIterable {
  /// `duplicate` makes a copy.
  case duplicate

  /// `front` brings them in front of all others.
  case front

  /// `forward` brings them in front of the next one.
  case forward

  /// `backward` sends them behind the next one.
  case backward

  /// `back` sends them behind all others.
  case back

  /// `lock` protects them.
  case lock

  /// `unlock` ends the protection.
  case unlock

  /// `hide` takes them off the video.
  case hide

  /// `showAll` brings back everything that was hidden.
  case showAll

  /// `remove` takes them out of the project.
  case remove

  /// `name` is what the user reads.
  ///
  /// `LocalizedStringResource`. In the language of the app.
  public var name: LocalizedStringResource {
    switch self {
    case .duplicate: .commandDuplicate
    case .front: .commandFront
    case .forward: .commandForward
    case .backward: .commandBackward
    case .back: .commandBack
    case .lock: .commandLock
    case .unlock: .commandUnlock
    case .hide: .commandHide
    case .showAll: .commandShowAll
    case .remove: .commandRemove
    }
  }

  /// `symbol` is the small picture before the name.
  ///
  /// `String`. Its name among Apple's symbols.
  public var symbol: String {
    switch self {
    case .duplicate: "plus.square.on.square"
    case .front: "square.3.layers.3d.top.filled"
    case .forward: "square.2.layers.3d.top.filled"
    case .backward: "square.2.layers.3d.bottom.filled"
    case .back: "square.3.layers.3d.bottom.filled"
    case .lock: "lock"
    case .unlock: "lock.open"
    case .hide: "eye.slash"
    case .showAll: "eye"
    case .remove: "trash"
    }
  }

  /// `order` is where this brings the items.
  ///
  /// `ItemOrder?`. `nil` if it does something else.
  var order: ItemOrder? {
    switch self {
    case .front: .front
    case .forward: .forward
    case .backward: .backward
    case .back: .back
    default: nil
    }
  }
}
