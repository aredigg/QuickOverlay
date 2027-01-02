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

    /// `files` stand for the open files of the recording.
    ///
    /// `[UUID?]`. In the right order. A file that is opened once more is another one, because the
    /// old one cannot be read any more. `nil` for each one that is not open.
    let files: [UUID?]

    /// `isPossible` tells whether there is something to open.
    ///
    /// `Bool`. `false` if a file is missing.
    var isPossible: Bool { clip != nil && !files.contains(nil) }
  }

  /// `Outcome` is what becomes of a recording that is opened.
  ///
  /// ## Purpose
  ///
  /// The user must not hear of a problem with a recording that nobody waits for any more.
  private enum Outcome {
    /// `ready(_:)` means that the recording can be played.
    ///
    /// `OpenClip`. The recording.
    case ready(OpenClip)

    /// `failed(_:)` means that it cannot be played.
    ///
    /// `any ExplainedError`. What has gone wrong.
    case failed(any ExplainedError)
  }

  /// `Opening` is the work on a recording that will be seen.
  ///
  /// ## Purpose
  ///
  /// If the view asks for a recording once more while it is being opened, nothing is done twice.
  private struct Opening {
    /// `request` tells which recording it is.
    ///
    /// `Request`. Nobody waits for the work any more as soon as there is another one.
    let request: Request

    /// `work` opens it.
    ///
    /// `Task<Outcome?, Never>`. Returns `nil` if nobody needs it any more.
    let work: Task<Outcome?, Never>
  }

  /// `Wish` tells what happens as soon as a recording is seen.
  ///
  /// ## Purpose
  ///
  /// It is only for this recording. If the user chooses another one, that stands still.
  private struct Wish {
    /// `clip` stands for the recording.
    ///
    /// `ProjectClip.ID?`. The one that was chosen last.
    let clip: ProjectClip.ID?

    /// `speed` is how fast it will be played.
    ///
    /// `Double`. Never 0.
    let speed: Double

    /// `display` keeps the display awake already now.
    ///
    /// `AwakeDisplay`. Otherwise it could go dark while a slow disk delivers the recording.
    let display = AwakeDisplay(for: "playback")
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
  /// `OpenClip?`. It is behind the visible one, and draws its first picture there. `nil` as long as
  /// it is not open, and as soon as it is seen.
  private(set) var next: OpenClip?

  /// `opening` is the work on `next`.
  ///
  /// `Opening?`. `nil` if there is no such recording.
  private var opening: Opening?

  /// `isOpening` tells if the user has to wait.
  ///
  /// `Bool`. `true` until the recording is seen, or until something has gone wrong.
  private(set) var isOpening = false { didSet { shareDisk() } }

  /// `wish` tells what happens as soon as the recording is seen.
  ///
  /// `Wish?`. `nil` if it stands still then.
  private var wish: Wish?

  /// `speedAfterOpening` is how fast the recording is played as soon as it is seen.
  ///
  /// `Double?`. `nil` if it stands still then.
  var speedAfterOpening: Double? {
    get { wish?.speed }
    set { wish = newValue.map { Wish(clip: clip, speed: $0) } }
  }

  /// `isSeenTwice` tells if the video also has a window of its own.
  ///
  /// `Bool`. `false` at first. Every recording is then drawn for both windows.
  public var isSeenTwice = false {
    didSet { for clip in [visible, next] { clip?.screens.beSeenTwice(isSeenTwice) } }
  }

  /// `isVideoHidden` tells if the items are seen alone.
  ///
  /// `Bool`. `false` at first, so nobody has to wonder where the video is after opening a project.
  public var isVideoHidden = false {
    didSet { for clip in [visible, next] { clip?.screens.isVideoHidden = isVideoHidden } }
  }

  /// `error` tells why the recording cannot be opened.
  ///
  /// `(any ExplainedError)?`. `nil` if nothing is wrong. Missing files are not mentioned here.
  private(set) var error: (any ExplainedError)?

  /// `isClosed` tells that the window is gone.
  ///
  /// `Bool`. Nothing is opened any more then.
  private var isClosed = false

  /// `project` remembers where each recording stood.
  ///
  /// `OverlayProject`. The one that is open in the window.
  private let project: OverlayProject

  /// `media` holds the open files.
  ///
  /// `ProjectMedia`. It also has the right to read them.
  private let media: ProjectMedia

  /// `courtesy` lets the player use the disk before the telemetry is read.
  ///
  /// `DiskCourtesy`. The same for all recordings of the window. One can be opened while the one
  /// before is still seen.
  @ObservationIgnored private let courtesy = DiskCourtesy()

  /// `attention` notices when the player needs the disk.
  ///
  /// `Task<Void, Never>?`. Ends together with the preview.
  @ObservationIgnored private var attention: Task<Void, Never>?

  /// `init(of:in:)` creates a preview in which nothing is seen yet.
  ///
  /// - Parameters:
  ///   - media: `ProjectMedia`. Holds the open files of the project.
  ///   - project: `OverlayProject`. The project.
  init(of media: ProjectMedia, in project: OverlayProject) {
    self.media = media
    self.project = project
    let needs = Observations { [weak self] in self?.needsDisk }
    attention = Task { [weak self] in
      for await _ in needs { self?.shareDisk() }
    }
  }

  /// `deinit` stops looking at the player.
  deinit {
    attention?.cancel()
  }

  /// `needsDisk` tells if the user waits for pictures, or will soon.
  ///
  /// `Bool`. `true` while a recording is opened or played.
  private var needsDisk: Bool { isOpening || visible?.player.needsDisk == true }

  /// `shareDisk()` tells those who read telemetry how much of the disk they may use.
  ///
  /// When a recording is opened, this happens at once, before anything of it is read.
  private func shareDisk() { courtesy.giveWay(needsDisk) }

  /// `problem` tells why nothing can be seen.
  ///
  /// `(any ExplainedError)?`. Also if the recording is open, but its pictures cannot be read or
  /// drawn.
  var problem: (any ExplainedError)? {
    if let error = visible?.screens.error { return error }
    return error ?? visible?.player.problem
  }

  /// `isWaiting` tells if the user has to wait.
  ///
  /// `Bool`. `true` while a recording is opened, and if the disk of the one that is seen does not
  /// answer.
  var isWaiting: Bool { isOpening || visible?.player.isWaiting == true }

  /// `request(for:)` tells what can be opened of a recording now.
  ///
  /// - Parameter clip: `ProjectClip?`. The recording. `nil` for nothing.
  /// - Returns: `Request`. Changes when one of the files has been opened.
  func request(for clip: ProjectClip?) -> Request {
    Request(clip: clip?.id, files: clip?.files.map(media.opening) ?? [])
  }

  /// `show(_:)` opens a recording, and waits until it is seen.
  ///
  /// The one before stands still from now on. This does not end while the window cannot be seen. If
  /// the user chooses another recording meanwhile, cancel this first. If the recording is seen
  /// already, nothing happens. If one of its files was opened again, it stays at the same place.
  ///
  /// - Parameter clip: `ProjectClip?`. The recording. If one of its files is not open, or if this
  ///   is `nil`, nothing is seen.
  func show(_ clip: ProjectClip?) async {
    let request = request(for: clip)
    self.clip = clip?.id
    if wish?.clip != clip?.id { wish = nil }
    error = nil
    if visible?.request != request { leave() }
    guard let clip, request.isPossible, visible?.request != request, !isClosed else {
      if visible?.request != request { visible = nil }
      (next, opening, wish, isOpening) = (nil, nil, nil, false)
      return
    }
    isOpening = true
    let outcome = await open(clip, for: request).value
    guard !Task.isCancelled, !isClosed else { return }
    switch outcome {
    case .ready(let clip): await appear(clip)
    case .failed(let error):
      (visible, opening, wish, isOpening, self.error) = (nil, nil, nil, false, error)
    case nil: break
    }
  }

  /// `leave()` stops the recording that is seen, and remembers its place.
  private func leave() {
    visible?.player.stop()
    notePlace()
  }

  /// `part` is what the user wants to have of the recording that is seen.
  ///
  /// `ChosenPart`. The whole recording if nothing is marked.
  var part: ChosenPart {
    let clip = visible?.request.clip
    return project.snapshot.clips.first { $0.id == clip }?.part ?? ChosenPart()
  }

  /// `mark(_:as:)` changes which part of this recording the user wants to have.
  ///
  /// Nothing happens if it is the same as before.
  ///
  /// - Parameters:
  ///   - name: `LocalizedStringResource`. What the user does, for the menu "Edit".
  ///   - change: `(inout ChosenPart) -> Void`. Marks something.
  func mark(_ name: LocalizedStringResource, as change: (inout ChosenPart) -> Void) {
    var part = part
    change(&part)
    guard part != self.part, let clip = visible?.request.clip else { return }
    project.change(name) { project in
      for index in project.clips.indices where project.clips[index].id == clip {
        project.clips[index].part = part.isWhole ? nil : part
      }
    }
  }

  /// `notePlace()` lets the project remember what is seen now.
  ///
  /// The recording is seen there again when the user returns to it, or opens the project again.
  func notePlace() {
    if let visible, let clip = visible.request.clip { project.note(clip, at: visible.time) }
  }

  /// `letGo()` gives up all recordings of which a file was closed.
  ///
  /// Otherwise, the view does this a moment later. But macOS does not wait for it when it ejects a
  /// disk, and nothing happens in a window that nobody can see.
  func letGo() {
    let isGone = { [media] (request: Request) in
      !request.files.allSatisfy { $0.map(media.isOpen) == true }
    }
    if let visible, isGone(visible.request) {
      leave()
      self.visible = nil
    }
    if let opening, isGone(opening.request) {
      (next, self.opening, wish, isOpening) = (nil, nil, nil, false)
    }
  }

  /// `close()` stops the recording and lets go of it, because its window is closed.
  ///
  /// macOS can hold on to the window for a while, and the views in it still work until then. So
  /// this is the end, also for a recording that is being opened.
  public func close() {
    visible?.player.stop()
    (visible, next, opening, wish, isOpening, isClosed) = (nil, nil, nil, nil, false, true)
  }

  /// `open(_:for:)` opens a recording, unless this has begun already.
  ///
  /// - Parameters:
  ///   - clip: `ProjectClip`. The recording.
  ///   - request: `Request`. Tells which of its files are open. It must be possible.
  /// - Returns: `Task<Outcome?, Never>`. The work. Nobody can cancel it, because macOS would not
  ///   allow that either. If it is not needed any more, its result is thrown away.
  private func open(_ clip: ProjectClip, for request: Request) -> Task<Outcome?, Never> {
    if let opening, opening.request == request { return opening.work }
    let work = Task { () -> Outcome? in
      let outcome = await load(clip, for: request)
      guard opening?.request == request else { return nil }
      if case .ready(let clip) = outcome { next = clip }
      return outcome
    }
    (next, opening) = (nil, Opening(request: request, work: work))
    return work
  }

  /// `load(_:for:)` prepares everything that a recording needs.
  ///
  /// - Parameters:
  ///   - clip: `ProjectClip`. The recording.
  ///   - request: `Request`. Why it is opened.
  /// - Returns: `Outcome?`. `nil` if nobody needs it any more.
  private func load(_ clip: ProjectClip, for request: Request) async -> Outcome? {
    let videos = clip.files.compactMap(media.video)
    let format = videos.lazy.compactMap(\.pictures?.picture).first
    let size = format.flatMap { PictureSize(width: $0.width, height: $0.height) }
    let recording = JoinedVideo(videos)
    async let processor = Result(catching: GraphicsProcessor.init)
    let telemetry = TelemetryReading(of: recording, courtesy: courtesy)
    let player = await player(for: recording, from: clip.files.map(\.place))
    let screen = await processor
    guard opening?.request == request else { return nil }
    switch (player, screen, size) {
    case (.success(let player?), .success(let processor), let size?):
      let place = project.snapshot.clips.first { $0.id == clip.id }?.place
      if let place { player.go(to: player.times.index(at: place)) }
      let screens = ClipScreens(of: player.pictures, on: processor)
      screens.beSeenTwice(isSeenTwice)
      screens.isVideoHidden = isVideoHidden
      let items = ShownItems(of: project, with: telemetry, on: screens, space: size.space)
      return .ready(
        OpenClip(
          request: request, name: clip.name, size: size, player: player, screens: screens,
          telemetry: telemetry, items: items))
    case (.failure(let error), _, _): return .failed(error)
    case (_, .failure(let error), _): return .failed(error)
    default: return .failed(MediaError.noPictures)
    }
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
  /// Nothing happens if it is given up before.
  ///
  /// - Parameter clip: `OpenClip`. The recording. It is behind the one before until then.
  private func appear(_ clip: OpenClip) async {
    let states = Observations { self.next?.id != clip.id || clip.screen.state != .preparing }
    for await isDecided in states where isDecided { break }
    guard !Task.isCancelled, next?.id == clip.id else { return }
    if let speedAfterOpening { clip.player.play(at: speedAfterOpening) }
    (visible, next, opening, wish, isOpening) = (clip, nil, nil, nil, false)
  }
}
