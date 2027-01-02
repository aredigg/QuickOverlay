// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import OverlayInterface

/// `PlaybackMenu` has the commands that play the video.
///
/// ## Purpose
///
/// Its keys work without holding down ⌘, as in other apps for video. So this menu must leave them
/// to a text that the user is writing, and to other windows such as the one that opens files.
///
/// It also takes care of keys that are held down. For every key, macOS lights up the title of the
/// menu, and stops the whole app for up to 0.05 s to make sure that this is seen. But a held key
/// comes again every 0.03 s. Then the app would do nothing else any more.
final class PlaybackMenu: NSMenu {
  /// `steps` are the commands that are done again and again while their key is held down.
  ///
  /// `[Selector]`. All others are done only once. Otherwise a held key would start and stop the
  /// video many times a second.
  private let steps = [
    #selector(ProjectDocument.showPreviousFrame(_:)), #selector(ProjectDocument.showNextFrame(_:)),
  ]

  /// `init(with:)` creates the menu with all its commands.
  ///
  /// - Parameter choices: `[Double]`. The speeds that can be chosen.
  @MainActor convenience init(with choices: [Double]) {
    self.init(title: String(localized: .playbackMenu))
    add(.play, #selector(ProjectDocument.playOrPause(_:)), " ", [], symbol: "playpause")
    add(.playForward, #selector(ProjectDocument.playForwards(_:)), "l", [])
    add(.playBackward, #selector(ProjectDocument.playBackwards(_:)), "j", [])
    add(.stop, #selector(ProjectDocument.stopPlaying(_:)), "k", [])
    addItem(.separator())
    add(
      .previousFrame, #selector(ProjectDocument.showPreviousFrame(_:)),
      String(NSEvent.SpecialKey.leftArrow.unicodeScalar), [], symbol: "backward.frame")
    add(
      .nextFrame, #selector(ProjectDocument.showNextFrame(_:)),
      String(NSEvent.SpecialKey.rightArrow.unicodeScalar), [], symbol: "forward.frame")
    add(
      .goToBeginning, #selector(ProjectDocument.goToBeginning(_:)),
      String(NSEvent.SpecialKey.home.unicodeScalar), [], symbol: "backward.end")
    add(
      .goToEnd, #selector(ProjectDocument.goToEnd(_:)),
      String(NSEvent.SpecialKey.end.unicodeScalar), [], symbol: "forward.end")
    addItem(.separator())
    add(.markStart, #selector(ProjectDocument.markStart(_:)), "i", [])
    add(.markEnd, #selector(ProjectDocument.markEnd(_:)), "o", [])
    add(.clearMarks, #selector(ProjectDocument.clearMarks(_:)), "x", .option)
    add(
      .loop, #selector(ProjectDocument.switchLoop(_:)), "l", [.command, .shift], symbol: "repeat")
    addItem(.separator())
    let speeds = NSMenu(title: String(localized: .speedMenu))
    for speed in choices {
      speeds.addItem(
        withTitle: Playback.name(of: speed), action: #selector(ProjectDocument.changeSpeed(_:)),
        keyEquivalent: ""
      ).representedObject = speed
    }
    add(speeds)
  }

  /// `update()` brings the commands up to date, before the user sees them.
  ///
  /// Only a project knows whether its video is played. If the last one is closed meanwhile, the
  /// first command still has its other name. So this gives it back the normal one before anybody is
  /// asked.
  override func update() {
    items.first?.title = String(localized: .play)
    super.update()
  }

  /// `performKeyEquivalent(with:)` does the command that belongs to a key.
  ///
  /// The arrow keys are for the items on the video if the user has selected one.
  /// If the command is not possible now, the key does nothing. macOS always calls this on the main
  /// thread, although it does not promise that to Swift.
  ///
  /// - Parameter event: `NSEvent`. The key.
  /// - Returns: `Bool`. `false` if the key means something else. macOS then gives it to the window.
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    let window = event.window
    guard let project = MainActor.assumeIsolated({ Self.project(listeningIn: window) }) else {
      return false
    }
    if event.specialKey == .leftArrow || event.specialKey == .rightArrow,
      MainActor.assumeIsolated({
        project.workspace.areArrowsForItems && window == project.windowForSheet
      })
    {
      return false
    }
    guard event.isARepeat, let item = item(for: event), let action = item.action else {
      return super.performKeyEquivalent(with: event)
    }
    update()
    if item.isEnabled, steps.contains(action) {
      MainActor.assumeIsolated {
        _ = NSApplication.shared.sendAction(action, to: project, from: nil)
      }
    }
    return true
  }

  /// `project(listeningIn:)` finds the project whose video is played with the keys.
  ///
  /// - Parameter window: `NSWindow?`. The window in which a key was pressed.
  /// - Returns: `ProjectDocument?`. `nil` if this is not the window of a project, or if a text is
  ///   being written there. The title of the window can be such a text.
  @MainActor private static func project(listeningIn window: NSWindow?) -> ProjectDocument? {
    guard let window, let content = window.contentView else { return nil }
    if let focus = window.firstResponder as? NSView {
      guard focus.isDescendant(of: content), !(focus is NSText) else { return nil }
    }
    return NSDocumentController.shared.document(for: window) as? ProjectDocument
  }

  /// `item(for:)` finds the command that belongs to a key.
  ///
  /// - Parameter event: `NSEvent`. The key.
  /// - Returns: `NSMenuItem?`. The command. `nil` if other keys are held down with it.
  private func item(for event: NSEvent) -> NSMenuItem? {
    guard event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift]) else {
      return nil
    }
    return items.first { $0.keyEquivalent == event.charactersIgnoringModifiers }
  }
}
