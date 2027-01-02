// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Observation
public import OverlayModel
public import OverlayRendering
public import QuartzCore

/// `PreviewScreen` shows a recording, and everything that is drawn onto it.
///
/// ## Purpose
///
/// The interface only says what is drawn onto the video, and how large it is. A thread of its own
/// does the rest. So the video goes on, even if the interface is busy for a moment.
///
/// Each opened recording has a screen of its own. So the interface can keep the old one until the
/// new one has something to show, and nothing flashes. If nothing changes, a screen does nothing.
@Observable @MainActor public final class PreviewScreen {
  /// `State` tells how the drawing gets on.
  ///
  /// ## Purpose
  ///
  /// It takes a moment until the first picture is seen, and something can go wrong at any time.
  public enum State: Sendable, Equatable {
    /// `preparing` means that nothing is seen yet.
    case preparing

    /// `showing` means that the right picture is seen.
    case showing

    /// `failed(_:)` means that the picture could not be drawn, and that an old one may be seen.
    ///
    /// `RenderingError`. Tells why. The next picture is tried nevertheless.
    case failed(RenderingError)
  }

  /// `layer` is the place for the pictures.
  ///
  /// `CAMetalLayer`. A view puts it into a window. It must not change the size of its pictures.
  public let layer: CAMetalLayer

  /// `state` tells how the drawing gets on.
  ///
  /// `State`. `preparing` at first.
  public private(set) var state = State.preparing

  /// `number` tells which picture of the recording is seen.
  ///
  /// `Int?`. Its place in the list of all pictures. `nil` if nothing was seen yet since the last
  /// jump of the player. This is always up to date, but the interface is told at most ten times in
  /// a second that another picture is seen. Nobody can read faster, and every change is work for
  /// the interface.
  public var number: Int? {
    access(keyPath: \.number)
    return pictures.place
  }

  /// `overlay` tells what is drawn onto the video.
  ///
  /// `(any Overlay)?`. `nil` for nothing.
  public private(set) var overlay: (any Overlay)?

  /// `isVideoHidden` tells if the overlay is seen alone.
  ///
  /// `Bool`. `false` at first. Gray squares are seen instead of the video. The overlay goes on
  /// showing the values of the picture that would be seen.
  public var isVideoHidden = false {
    didSet { if isVideoHidden != oldValue { mailbox.hideVideo(isVideoHidden) } }
  }

  /// `pictures` knows which picture was drawn last.
  ///
  /// `PlayerPictures`. The drawing thread takes them from there.
  private let pictures: PlayerPictures

  /// `mailbox` connects the interface with the drawing thread.
  ///
  /// `ScreenMailbox`. Any thread can use it.
  private let mailbox: ScreenMailbox

  /// `thread` draws.
  ///
  /// `ScreenThread`. It ends together with this.
  private let thread: ScreenThread

  /// `init(of:on:clock:)` prepares a screen.
  ///
  /// Nothing is drawn before a size is known.
  ///
  /// - Parameters:
  ///   - pictures: `PlayerPictures`. The pictures of a recording. No other screen may show them.
  ///   - processor: `GraphicsProcessor`. Does the work.
  ///   - clock: `some Clock<Duration>`. Tells when the interface learns about the next picture.
  public init(
    of pictures: PlayerPictures, on processor: GraphicsProcessor,
    clock: some Clock<Duration> = .continuous
  ) {
    self.pictures = pictures
    layer = processor.makeLayer()
    mailbox = ScreenMailbox(ringing: pictures.bell)
    thread = ScreenThread(of: pictures, for: layer, on: processor, with: mailbox)
    thread.start()
    Task { [weak self, states = mailbox.states] in
      for await state in states { self?.state = state }
    }
    Task { [weak self, changes = mailbox.changes] in
      for await _ in changes {
        self?.withMutation(keyPath: \.number) {}
        try? await clock.sleep(for: .milliseconds(100))
      }
    }
  }

  /// `deinit` ends the drawing.
  isolated deinit { thread.close() }

  /// `show(_:)` changes what is drawn onto the video.
  ///
  /// - Parameter overlay: `(any Overlay)?`. `nil` for nothing.
  public func show(_ overlay: (any Overlay)?) {
    self.overlay = overlay
    mailbox.show(overlay)
  }

  /// `resize(to:)` changes how large the video is.
  ///
  /// - Parameter size: `PictureSize?`. In pixels of the screen. `nil` if there is no place for it.
  public func resize(to size: PictureSize?) {
    mailbox.resize(to: size)
  }
}
