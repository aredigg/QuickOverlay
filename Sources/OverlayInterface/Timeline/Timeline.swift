// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
public import Observation
import OverlayFoundation
import OverlayModel

/// `Timeline` is what the user sees of a recording below the video.
///
/// ## Purpose
///
/// The menu bar, the buttons and the mouse zoom in the same way. Every window has its own timeline.
@Observable @MainActor public final class Timeline {
  /// `key` is the name under which `isShown` is stored.
  ///
  /// `String`. In the settings of the app.
  private static let key = "isTimelineShown"

  /// `isShown` tells if the timeline is in the window.
  ///
  /// `Bool`. Each window has its own. The app remembers the last choice for new windows.
  public var isShown: Bool {
    didSet { UserDefaults.standard.set(isShown, forKey: Self.key) }
  }

  /// `measure` is what the user wants to see as a curve.
  ///
  /// `ItemMeasure?`. `nil` for what the app suggests.
  var measure: ItemMeasure?

  /// `scale` tells where each moment is.
  ///
  /// `TimelineScale?`. `nil` if there is no recording.
  private(set) var scale: TimelineScale?

  /// `playback` plays the recording.
  ///
  /// `Playback`. Knows the present picture.
  private let playback: Playback

  /// `init(of:)` creates the timeline of a window.
  ///
  /// - Parameter playback: `Playback`. Plays the recording.
  init(of playback: Playback) {
    self.playback = playback
    isShown = UserDefaults.standard.object(forKey: Self.key) as? Bool ?? true
  }

  /// `canZoomIn` tells if less time can be seen.
  ///
  /// `Bool`. `false` if single pictures are seen already.
  public var canZoomIn: Bool { isShown && scale.map { $0.zoom < $0.largestZoom } == true }

  /// `canZoomOut` tells if more time can be seen.
  ///
  /// `Bool`. `false` if the whole recording is seen already.
  public var canZoomOut: Bool { isShown && scale.map { $0.zoom > 1 } == true }

  /// `zoomIn()` shows half as much time.
  public func zoomIn() { zoom(by: 2) }

  /// `zoomOut()` shows twice as much time.
  public func zoomOut() { zoom(by: 0.5) }

  /// `showAll()` shows the whole recording.
  public func showAll() { zoom(by: 0) }

  /// `zoom(by:)` zooms around the present picture.
  ///
  /// - Parameter factor: `Double`. More than 1 to see less time. 0 to see everything.
  private func zoom(by factor: Double) {
    guard let scale else { return }
    let time = playback.time
    zoom(by: factor, around: scale.contains(time) ? scale.place(of: time) : scale.width / 2)
  }

  /// `zoom(by:around:)` shows more or less time.
  ///
  /// - Parameters:
  ///   - factor: `Double`. More than 1 to see less time. 0 to see everything.
  ///   - place: `Double`. In points from the left edge. What is there stays.
  func zoom(by factor: Double, around place: Double) { scale?.zoom(by: factor, around: place) }

  /// `scroll(to:)` shows another part of the recording.
  ///
  /// - Parameter offset: `Double`. In points from the start of the recording.
  func scroll(to offset: Double) {
    if let point = scale?.point { scale?.scroll(to: offset * point) }
  }

  /// `adapt(to:)` shows another recording, or uses another width.
  ///
  /// What the user sees of a recording stays if only the width changes.
  ///
  /// - Parameter new: `TimelineScale?`. Shows a whole recording. `nil` if there is none.
  func adapt(to new: TimelineScale?) {
    guard let new, scale?.length == new.length else {
      scale = new
      return
    }
    scale?.resize(to: new.width)
  }

  /// `follow(from:to:)` keeps the present picture in sight.
  ///
  /// If the user has scrolled to another place while the video is played, it stays there.
  ///
  /// - Parameters:
  ///   - old: `VideoTime`. The picture before.
  ///   - new: `VideoTime`. The picture that is seen now.
  func follow(from old: VideoTime, to new: VideoTime) {
    if !playback.isPlaying || scale?.contains(old) == true { scale?.reveal(new) }
  }

  /// `suggestion(among:)` is the curve that the user sees first.
  ///
  /// - Parameter measured: `[ItemMeasure]`. What the camera has measured.
  /// - Returns: `ItemMeasure?`. What the user has chosen, or else what is most useful to find a
  ///   moment. `nil` if nothing is known.
  func suggestion(among measured: [ItemMeasure]) -> ItemMeasure? {
    let best: [ItemMeasure?] = [measure, .speed, .speedInSpace, .totalAcceleration, .soundLevel]
    return best.lazy.compactMap(\.self).first(where: measured.contains) ?? measured.first
  }
}
