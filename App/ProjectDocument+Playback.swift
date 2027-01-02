// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import OverlayInterface

extension ProjectDocument {
  /// `playOrPause(_:)` plays the recording that is seen, or stops it.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func playOrPause(_ sender: Any?) {
    workspace.playback.toggle()
  }

  /// `playForwards(_:)` plays the recording, or makes it faster.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func playForwards(_ sender: Any?) {
    workspace.playback.playForwards()
  }

  /// `playBackwards(_:)` plays the recording backwards, or makes that faster.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func playBackwards(_ sender: Any?) {
    workspace.playback.playBackwards()
  }

  /// `stopPlaying(_:)` stops at the picture that is seen.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func stopPlaying(_ sender: Any?) {
    workspace.playback.stop()
  }

  /// `showPreviousFrame(_:)` stops, and goes back by one picture.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func showPreviousFrame(_ sender: Any?) {
    workspace.playback.step(by: -1)
  }

  /// `showNextFrame(_:)` stops, and goes on by one picture.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func showNextFrame(_ sender: Any?) {
    workspace.playback.step(by: 1)
  }

  /// `goToBeginning(_:)` goes to the first picture.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func goToBeginning(_ sender: Any?) {
    workspace.playback.goToStart()
  }

  /// `goToEnd(_:)` goes to the last picture.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func goToEnd(_ sender: Any?) {
    workspace.playback.goToEnd()
  }

  /// `changeSpeed(_:)` chooses how fast recordings are played.
  ///
  /// - Parameter sender: `Any?`. The menu item. It knows the speed.
  @objc func changeSpeed(_ sender: Any?) {
    if let speed = (sender as? NSMenuItem)?.representedObject as? Double {
      workspace.playback.changeSpeed(to: speed)
    }
  }

  /// `markStart(_:)` lets the part to export begin with the picture that is seen.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func markStart(_ sender: Any?) { workspace.playback.markStart() }

  /// `markEnd(_:)` lets the part to export end with the picture that is seen.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func markEnd(_ sender: Any?) { workspace.playback.markEnd() }

  /// `clearMarks(_:)` chooses the whole recording again.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func clearMarks(_ sender: Any?) { workspace.playback.clearMarks() }

  /// `switchLoop(_:)` starts or stops to play the marked part again and again.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func switchLoop(_ sender: Any?) { workspace.playback.isLooping.toggle() }

  /// `canPlay(with:)` tells whether a command for the recording can be used now.
  ///
  /// It also brings the text and the check mark of the command up to date. macOS asks for this
  /// before it shows a menu, and whenever a key is pressed.
  ///
  /// - Parameter item: `NSMenuItem?`. The command.
  /// - Returns: `Bool`. `false` if there is nothing to play, or if the user has to answer a
  ///   question first.
  func canPlay(with item: NSMenuItem?) -> Bool {
    let playback = workspace.playback
    if item?.action == #selector(playOrPause(_:)) {
      item?.title = String(localized: playback.isPlaying ? .pause : .play)
    } else if let speed = item?.representedObject as? Double {
      item?.state = speed == playback.chosenSpeed ? .on : .off
    } else if item?.action == #selector(switchLoop(_:)) {
      item?.state = playback.isLooping ? .on : .off
    }
    switch item?.action {
    case #selector(markStart(_:)), #selector(markEnd(_:)):
      guard playback.canMark else { return false }
    case #selector(clearMarks(_:)): guard playback.canClearMarks else { return false }
    default: break
    }
    return playback.isPossible && windowForSheet?.attachedSheet == nil
  }
}
