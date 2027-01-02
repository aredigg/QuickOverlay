// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import OverlayInterface
import OverlayModel

/// `MenuBar` holds the commands of the app.
///
/// ## Purpose
///
/// Everything that the app can do is in the menu bar, so that it can be found, and be done with the
/// keyboard. macOS adds some commands of its own.
@MainActor struct MenuBar {
  /// `main` holds all menus.
  ///
  /// `NSMenu`. One entry for each menu, from left to right.
  let main = NSMenu()

  /// `services` is the menu with functions of other apps.
  ///
  /// `NSMenu`. Empty. macOS fills it.
  private let services = NSMenu(title: String(localized: .services))

  /// `windows` is the menu that lists all windows.
  ///
  /// `NSMenu`. macOS adds a line for each window.
  private let windows = NSMenu(title: String(localized: .windowMenu))

  /// `help` is the menu with the guide.
  ///
  /// `NSMenu`. macOS adds a field that finds commands.
  private let help = NSMenu(title: String(localized: .helpMenu))

  /// `init()` makes all menus, without showing them.
  init() {
    let app = NSMenu()
    app.add(.about, #selector(AppDelegate.showAbout(_:)))
    app.addItem(.separator())
    app.add(services)
    app.addItem(.separator())
    app.add(.hide, #selector(NSApplication.hide(_:)), "h")
    app.add(
      .hideOthers, #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
    app.add(.showAll, #selector(NSApplication.unhideAllApplications(_:)))
    app.addItem(.separator())
    app.add(.quit, #selector(NSApplication.terminate(_:)), "q")

    let file = NSMenu(title: String(localized: .fileMenu))
    file.add(.newProject, #selector(NSDocumentController.newDocument(_:)), "n")
    file.add(.openProject, #selector(NSDocumentController.openDocument(_:)), "o")
    file.addItem(.separator())
    file.add(.addVideos, #selector(ProjectDocument.addVideos(_:)), "i", symbol: "plus")
    file.add(
      .locateVideos, #selector(ProjectDocument.locateVideos(_:)), symbol: "questionmark.video")
    file.addItem(.separator())
    file.add(.close, #selector(NSWindow.performClose(_:)), "w")
    file.add(.save, #selector(NSDocument.save(_:)), "s")
    file.add(.duplicate, #selector(NSDocument.duplicate(_:)), "s", [.command, .shift])
    file.add(.saveAs, #selector(NSDocument.saveAs(_:)), "s", [.command, .shift, .option])
    file.items.last?.isAlternate = true
    file.add(.rename, #selector(NSDocument.rename(_:)))
    file.add(.move, #selector(NSDocument.move(_:)))
    file.add(.revert, #selector(NSDocument.revertToSaved(_:)))

    let edit = NSMenu(title: String(localized: .editMenu))
    edit.add(.undo, Selector(("undo:")), "z")
    edit.add(.redo, Selector(("redo:")), "z", [.command, .shift])
    edit.addItem(.separator())
    edit.add(.cut, #selector(NSText.cut(_:)), "x")
    edit.add(.copy, #selector(NSText.copy(_:)), "c")
    edit.add(.paste, #selector(NSText.paste(_:)), "v")
    edit.add(.delete, #selector(NSText.delete(_:)))
    edit.add(.selectAll, #selector(NSText.selectAll(_:)), "a")
    edit.add(.duplicate, "d")
    edit.addItem(.separator())
    edit.add(
      .moveUp, #selector(ProjectDocument.moveVideosUp(_:)),
      String(NSEvent.SpecialKey.upArrow.unicodeScalar), [.command, .control], symbol: "arrow.up")
    edit.add(
      .moveDown, #selector(ProjectDocument.moveVideosDown(_:)),
      String(NSEvent.SpecialKey.downArrow.unicodeScalar), [.command, .control],
      symbol: "arrow.down")
    edit.addItem(.separator())
    edit.add(
      .joinVideos, #selector(ProjectDocument.joinVideos(_:)), symbol: "arrow.trianglehead.merge")
    edit.add(
      .splitIntoFiles, #selector(ProjectDocument.splitVideos(_:)),
      symbol: "arrow.trianglehead.branch")

    let arrange = NSMenu(title: String(localized: .arrangeMenu))
    for (number, mode) in PlacementMode.allCases.enumerated() {
      arrange.add(mode.name, #selector(ProjectDocument.changePlacement(_:)), "\(number + 1)")
      arrange.items.last?.representedObject = mode
    }
    arrange.addItem(.separator())
    arrange.add(.front, "f", [.command, .shift])
    arrange.add(.forward, "f", [.command, .shift, .option])
    arrange.add(.backward, "b", [.command, .shift, .option])
    arrange.add(.back, "b", [.command, .shift])
    arrange.addItem(.separator())
    arrange.add(.lock, "l")
    arrange.add(.unlock, "l", [.command, .option])
    arrange.addItem(.separator())
    arrange.add(.hide)
    arrange.add(.showAll)

    let view = NSMenu(title: String(localized: .viewMenu))
    view.add(
      .showList, #selector(NSSplitViewController.toggleSidebar(_:)), "s", [.command, .control])
    view.add(
      .hideInformation, #selector(ProjectDocument.showInformation(_:)), "i",
      [.command, .option])
    view.add(
      .hideTimeline, #selector(ProjectDocument.showTimeline(_:)), "t", [.command, .shift])
    view.add(.showGuides, #selector(ProjectDocument.showGuides(_:)), ";")
    view.add(
      .onlyItems, #selector(ProjectDocument.hideVideo(_:)), "o", [.command, .shift],
      symbol: "checkerboard.rectangle")
    view.addItem(.separator())
    view.add(.zoomIn, #selector(ProjectDocument.zoomIn(_:)), "+")
    view.add(.zoomOut, #selector(ProjectDocument.zoomOut(_:)), "-")
    view.add(.wholeRecording, #selector(ProjectDocument.showWholeRecording(_:)), "0")
    view.addItem(.separator())
    view.add(
      .openVideoWindow, #selector(ProjectDocument.showVideoWindow(_:)), "v", [.command, .option],
      symbol: "macwindow.on.rectangle")
    view.add(
      .videoFullScreen, #selector(ProjectDocument.showVideoInFullScreen(_:)), "f",
      [.command, .option], symbol: "play.rectangle")
    view.add(
      .enterFullScreen, #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])

    windows.add(.minimize, #selector(NSWindow.performMiniaturize(_:)), "m")
    windows.add(.zoom, #selector(NSWindow.performZoom(_:)))
    windows.addItem(.separator())
    windows.add(.bringAllToFront, #selector(NSApplication.arrangeInFront(_:)))

    help.add(.guide, #selector(AppDelegate.showGuide(_:)), "?")

    let playback = PlaybackMenu(with: Playback.speeds)
    for menu in [app, file, edit, arrange, view, playback, windows, help] { main.add(menu) }
  }

  /// `install(in:)` shows the menus.
  ///
  /// - Parameter application: `NSApplication`. The app. It is told which menus it may extend.
  func install(in application: NSApplication) {
    application.servicesMenu = services
    application.windowsMenu = windows
    application.helpMenu = help
    application.mainMenu = main
  }
}

extension NSMenu {
  /// `add(_:_:_:_:symbol:)` puts a command at the end of the menu.
  ///
  /// - Parameters:
  ///   - title: `LocalizedStringResource`. What the user reads.
  ///   - action: `Selector`. What happens. The first object that knows it is asked, beginning with
  ///     the window that is in front. The command is dimmed if there is none.
  ///   - key: `String`. The key for it, or nothing.
  ///   - modifiers: `NSEvent.ModifierFlags`. The keys to hold down with it.
  ///   - symbol: `String?`. The name of the small picture before the title. macOS chooses one for
  ///     commands that it knows.
  func add(
    _ title: LocalizedStringResource, _ action: Selector, _ key: String = "",
    _ modifiers: NSEvent.ModifierFlags = .command, symbol: String? = nil
  ) {
    let item = addItem(withTitle: String(localized: title), action: action, keyEquivalent: key)
    item.keyEquivalentModifierMask = modifiers
    if let symbol { item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
  }

  /// `add(_:_:_:)` puts a command for the items on the video at the end of the menu.
  ///
  /// - Parameters:
  ///   - command: `ItemCommand`. The command.
  ///   - key: `String`. The key for it, or nothing.
  ///   - modifiers: `NSEvent.ModifierFlags`. The keys to hold down with it.
  func add(
    _ command: ItemCommand, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = .command
  ) {
    let action = #selector(ProjectDocument.changeItems(_:))
    add(command.name, action, key, modifiers, symbol: command.symbol)
    items.last?.representedObject = command
  }

  /// `add(_:)` puts a menu inside this one, at the end.
  ///
  /// - Parameter menu: `NSMenu`. The menu. Its title is shown.
  func add(_ menu: NSMenu) {
    addItem(withTitle: menu.title, action: nil, keyEquivalent: "").submenu = menu
  }
}
