// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import OverlayFoundation
import OverlayInterface
import OverlayModel

/// `AppDelegate` does what concerns the whole app, and not only one project.
///
/// ## Purpose
///
/// macOS tells it when the app starts, and the commands that work without a window end up here.
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
  /// `connecting` tells when a disk was connected.
  ///
  /// `NotificationCenter.ObservationToken?`. macOS tells it only as long as this exists.
  private var connecting: NotificationCenter.ObservationToken?

  /// `disconnecting` tells when a disk was removed.
  ///
  /// `NotificationCenter.ObservationToken?`. macOS tells it only as long as this exists.
  private var disconnecting: NotificationCenter.ObservationToken?

  /// `ejecting` tells when the user wants to eject a disk.
  ///
  /// `EjectionWatcher?`. macOS asks this app only as long as this exists.
  private var ejecting: EjectionWatcher?

  /// `projects` are all open projects.
  ///
  /// `[ProjectDocument]`. The oldest one first.
  private var projects: [ProjectDocument] {
    NSDocumentController.shared.documents.compactMap { $0 as? ProjectDocument }
  }

  /// `applicationWillFinishLaunching(_:)` prepares the app before the first window opens.
  ///
  /// macOS adds its own commands to the menu bar afterwards, such as those for dictation and full
  /// screen.
  ///
  /// - Parameter notification: `Notification`. Says that the app starts.
  func applicationWillFinishLaunching(_ notification: Notification) {
    OpenFileLimit.raise()
    MenuBar().install(in: NSApplication.shared)
    let (workspace, center) = (NSWorkspace.shared, NSWorkspace.shared.notificationCenter)
    connecting = center.addObserver(of: workspace, for: .didMountVolume) { [weak self] _ in
      self?.retryMissingVideos()
    }
    disconnecting = center.addObserver(of: workspace, for: .didUnmountVolume) { [weak self] _ in
      self?.checkVideos()
    }
    ejecting = EjectionWatcher { [weak self] disk in self?.letGo(of: disk) }
  }

  /// `applicationDidBecomeActive(_:)` looks for missing videos again, because the user may have
  /// put them back in the Finder.
  ///
  /// - Parameter notification: `Notification`. Says that the app is in front.
  func applicationDidBecomeActive(_ notification: Notification) {
    retryMissingVideos()
  }

  /// `applicationShouldTerminate(_:)` saves the places in the videos before the app ends.
  ///
  /// macOS has saved all other changes already. It does not ask the projects again.
  ///
  /// - Parameter sender: `NSApplication`. This app.
  /// - Returns: `NSApplication.TerminateReply`. macOS only has to wait if something is saved.
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    var isWaiting = false
    let isFinished = savePlaces {
      if isWaiting { sender.reply(toApplicationShouldTerminate: true) }
    }
    isWaiting = !isFinished
    return isFinished ? .terminateNow : .terminateLater
  }

  /// `savePlaces(_:)` saves where the user was in each video, in all projects.
  ///
  /// This does not use a task. If a task makes the app end, no other one is continued any more, and
  /// the app would wait forever.
  ///
  /// - Parameter completion: `() -> Void`. Called once, when all projects are finished.
  /// - Returns: `Bool`. `true` if this was so at once.
  @discardableResult func savePlaces(_ completion: @escaping () -> Void) -> Bool {
    var count = projects.count + 1
    let finish = {
      count -= 1
      if count == 0 { completion() }
    }
    for project in projects { project.savePlaces(finish) }
    finish()
    return count == 0
  }

  /// `retryMissingVideos()` opens the videos that are there again, in all projects.
  private func retryMissingVideos() {
    for project in projects { project.workspace.media.retry() }
  }

  /// `checkVideos()` finds out which videos are gone together with a disk, in all projects.
  private func checkVideos() {
    for project in projects { project.workspace.media.check() }
  }

  /// `letGo(of:)` closes the videos on a disk in all projects, so that macOS can eject it.
  ///
  /// If the disk stays, because another app still uses it, the videos are opened again as soon as
  /// the user returns to this app.
  ///
  /// - Parameter disk: `Disk`. The disk.
  func letGo(of disk: Disk) {
    for project in projects { project.workspace.letGo(of: disk) }
  }

  /// `application(_:open:)` adds the videos that were dropped on the symbol of the app, or that
  /// were opened with it in the Finder.
  ///
  /// They get a new project, unless there is one that is still empty. Projects do not end up here,
  /// because macOS opens them as documents.
  ///
  /// - Parameters:
  ///   - application: `NSApplication`. This app.
  ///   - urls: `[URL]`. Videos, and folders with videos.
  func application(_ application: NSApplication, open urls: [URL]) {
    let project =
      projects.first(where: \.workspace.isUnused)
      ?? (try? NSDocumentController.shared.openUntitledDocumentAndDisplay(true)) as? ProjectDocument
    project?.workspace.add(urls)
  }

  /// `applicationSupportsSecureRestorableState(_:)` lets macOS open the same windows again after a
  /// restart.
  ///
  /// - Parameter app: `NSApplication`. This app.
  /// - Returns: `Bool`. Always `true`: only data of known types is read back.
  func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    true
  }

  /// `showAbout(_:)` opens the window that tells which version this is.
  ///
  /// The window of the system shows the number, but not that the version is unfinished.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func showAbout(_ sender: Any?) {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
    let stage = Self.stage(of: version as? String ?? "")
    NSApplication.shared.orderFrontStandardAboutPanel(options: stage.map { [.version: $0] } ?? [:])
  }

  /// `showGuide(_:)` opens the guide in the browser.
  ///
  /// - Parameter sender: `Any?`. The menu item.
  @objc func showGuide(_ sender: Any?) {
    guard let guide = URL(string: "https://github.com/aredigg/QuickOverlay#readme") else { return }
    NSWorkspace.shared.open(guide)
  }

  /// `stage(of:)` names a version that is not finished.
  ///
  /// - Parameter version: `String`. The version of the app, such as `0.1.1`.
  /// - Returns: `String?`. A short text, or `nil` for a finished version.
  static func stage(of version: String) -> String? {
    version.hasPrefix("0.") ? String(localized: .preRelease) : nil
  }
}
