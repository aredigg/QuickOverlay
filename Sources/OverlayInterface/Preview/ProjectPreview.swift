// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MediaPipeline
import MovieContainer
public import Observation
import OverlayFoundation
public import OverlayModel
import OverlayRendering
import Telemetry

/// `ProjectPreview` opens the recording that is seen in the window.
///
/// ## Purpose
///
/// This takes about a tenth of a second, and longer if the disk is slow. The recording before it
/// stays until the first picture of the new one is really seen. So nothing flashes when the user
/// goes through the list.
@Observable @MainActor public final class ProjectPreview {
  /// `Request` tells which recording shall be seen, and what is there of it.
  ///
  /// ## Purpose
  ///
  /// The recording must be opened again when this changes, and only then. It does not matter where
  /// its files are, or what place it has in the list.
  struct Request: Equatable {
    /// `clip` stands for the recording.
    ///
    /// `ProjectClip.ID?`. `nil` if the project is empty.
    let clip: ProjectClip.ID?

    /// `files` stand for the files of the recording.
    ///
    /// `[MediaReference.ID?]`. In the right order. `nil` for each one that is not open.
    let files: [MediaReference.ID?]
  }

  /// `clip` stands for the recording that the user has chosen last.
  ///
  /// `ProjectClip.ID?`. `nil` at first. It may not be there any more.
  var clip: ProjectClip.ID?

  /// `visible` is the recording that is seen.
  ///
  /// `OpenClip?`. For a moment, this can still be the one before. `nil` if there is none.
  private(set) var visible: OpenClip?

  /// `next` is the recording that takes its place.
  ///
  /// `OpenClip?`. `nil` as long as it is not open, and as soon as it is seen.
  private(set) var next: OpenClip?

  /// `isOpening` tells if the user has to wait.
  ///
  /// `Bool`. `true` until the recording is seen, or until something has gone wrong.
  private(set) var isOpening = false

  /// `speedAfterOpening` is how fast the recording is played as soon as it is seen.
  ///
  /// `Double?`. `nil` if it stands still then.
  var speedAfterOpening: Double?

  /// `error` tells why the recording cannot be opened.
  ///
  /// `(any ExplainedError)?`. `nil` if nothing is wrong. Missing files are not mentioned here.
  private(set) var error: (any ExplainedError)?

  /// `isClosed` tells that the window is gone.
  ///
  /// `Bool`. Nothing is opened any more then.
  private var isClosed = false

  /// `media` holds the open files.
  ///
  /// `ProjectMedia`. It also has the right to read them.
  private let media: ProjectMedia

  /// `init(of:)` creates a preview in which nothing is seen yet.
  ///
  /// - Parameter media: `ProjectMedia`. Holds the open files of the project.
  init(of media: ProjectMedia) {
    self.media = media
  }

  /// `problem` tells why nothing can be seen.
  ///
  /// `(any ExplainedError)?`. Also if the recording is open, but its pictures cannot be drawn.
  var problem: (any ExplainedError)? {
    if case .failed(let error) = visible?.screen.state { return error }
    return error
  }

  /// `show(_:)` opens a recording, and waits until it is seen.
  ///
  /// The one before stands still from now on. This does not end while the window cannot be seen. If
  /// the user chooses another recording meanwhile, cancel this first.
  ///
  /// - Parameter clip: `ProjectClip?`. The recording. If one of its files is not open, or if this
  ///   is `nil`, nothing is seen.
  func show(_ clip: ProjectClip?) async {
    self.clip = clip?.id
    (next, error, speedAfterOpening) = (nil, nil, nil)
    visible?.player.stop()
    let files = clip?.files ?? []
    let videos = files.compactMap(media.video)
    isOpening = clip != nil && videos.count == files.count && !isClosed
    guard let clip, isOpening else {
      visible = nil
      return
    }
    let format = videos.lazy.compactMap(\.pictures?.picture).first
    let size = format.flatMap { PictureSize(width: $0.width, height: $0.height) }
    async let processor = Result(catching: GraphicsProcessor.init)
    let player = await player(for: JoinedVideo(videos), from: files.map(\.place))
    let screen = await processor
    guard !Task.isCancelled, !isClosed else { return }
    switch (player, screen, size) {
    case (.success(let player?), .success(let processor), let size?):
      let screen = PreviewScreen(of: player.pictures, on: processor)
      await appear(OpenClip(name: clip.name, size: size, player: player, screen: screen))
    case (.failure(let error), _, _): fail(with: error)
    case (_, .failure(let error), _): fail(with: error)
    default: fail(with: MediaError.noPictures)
    }
  }

  /// `close()` stops the recording and lets go of it, because its window is closed.
  ///
  /// macOS can hold on to the window for a while, and the views in it still work until then. So
  /// this is the end, also for a recording that is being opened.
  public func close() {
    visible?.player.stop()
    (visible, next, speedAfterOpening, isOpening, isClosed) = (nil, nil, nil, false, true)
  }

  /// `player(for:from:)` prepares playing a recording.
  ///
  /// - Parameters:
  ///   - recording: `JoinedVideo`. The recording.
  ///   - places: `[URL]`. Where its files are.
  /// - Returns: `Result<PreviewPlayer?, PlaybackError>`. The player, or why macOS cannot play the
  ///   recording. `nil` if it has no pictures.
  private func player(
    for recording: JoinedVideo, from places: [URL]
  ) async -> Result<PreviewPlayer?, PlaybackError> {
    await Result { () async throws(PlaybackError) in
      guard let playable = try await PlayableRecording(recording, from: places) else { return nil }
      return try await PreviewPlayer(playable)
    }
  }

  /// `appear(_:)` shows a recording as soon as its first picture is drawn.
  ///
  /// - Parameter clip: `OpenClip`. The recording. It is behind the one before until then.
  private func appear(_ clip: OpenClip) async {
    next = clip
    let states = Observations { self.isClosed || clip.screen.state != .preparing }
    for await isDecided in states where isDecided { break }
    guard !Task.isCancelled, !isClosed else { return }
    (visible, next, isOpening) = (clip, nil, false)
    if let speedAfterOpening { clip.player.play(at: speedAfterOpening) }
  }

  /// `fail(with:)` tells the user why the recording is not seen.
  ///
  /// - Parameter error: `any ExplainedError`. What has gone wrong.
  private func fail(with error: any ExplainedError) {
    (visible, isOpening, self.error) = (nil, false, error)
  }
}
