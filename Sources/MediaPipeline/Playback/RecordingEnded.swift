// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation

/// `RecordingEnded` is the message that Apple's player has come to the end of a recording.
///
/// ## Purpose
///
/// ``PreviewPlayer`` stops then. If the recording was played backwards, this is at its start. Apple
/// has not written this message in the new form that Swift can check.
struct RecordingEnded: NotificationCenter.AsyncMessage {
  /// `Subject` is who sends the message.
  typealias Subject = AVPlayerItem

  /// `name` is what Apple calls the message.
  ///
  /// `Notification.Name`. Many messages share one way.
  static var name: Notification.Name { AVPlayerItem.didPlayToEndTimeNotification }

  /// `makeMessage(_:)` translates the old form of the message.
  ///
  /// - Parameter notification: `Notification`. The old form. Nothing in it is needed.
  /// - Returns: `RecordingEnded?`. Never `nil`.
  static func makeMessage(_ notification: Notification) -> RecordingEnded? { RecordingEnded() }
}
