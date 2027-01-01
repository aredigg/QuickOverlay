// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
import MovieContainer
public import Observation
public import OverlayFoundation
public import Telemetry
public import UniformTypeIdentifiers

/// `ProjectMedia` holds the open videos of a project.
///
/// ## Purpose
///
/// The project only knows where its videos are. This opens them in the background, keeps them open,
/// and tells how far it is, so that the interface never waits for a disk.
@Observable @MainActor public final class ProjectMedia {
  /// `OpenFile` is a file that can be used.
  ///
  /// ## Purpose
  ///
  /// The right to read a file must last as long as the file is used. A file can be opened again, if
  /// its disk was removed and has come back. Whoever still uses the old one must learn of it.
  private struct OpenFile {
    /// `id` tells it from the same file if that is opened again.
    ///
    /// `UUID`. A new one each time.
    let id = UUID()

    /// `video` is the content.
    ///
    /// `RecordedVideo`. With its telemetry.
    let video: RecordedVideo

    /// `access` are the rights that were needed to open it.
    ///
    /// `[FileAccess]`. They last as long as this exists.
    let access: [FileAccess]
  }

  /// `FileState` is what has come out of a file of the project.
  ///
  /// ## Purpose
  ///
  /// The user must learn why a video cannot be used.
  private enum FileState {
    /// `open(_:)` means that the video can be used.
    ///
    /// `OpenFile`. The video.
    case open(OpenFile)

    /// `closed(_:)` means that the video cannot be used.
    ///
    /// `any ExplainedError`. The reason.
    case closed(any ExplainedError)
  }

  /// `Arrival` is a video that was opened because the user has pointed to it, or to its folder.
  ///
  /// ## Purpose
  ///
  /// It may be new, or a missing one, or one that the project has already.
  private struct Arrival {
    /// `file` says where the video is.
    ///
    /// `MediaReference`. As if it were new in the project.
    let file: MediaReference

    /// `video` is the content.
    ///
    /// `RecordedVideo`. With its telemetry.
    let video: RecordedVideo
  }

  /// `kinds` are the kinds of videos that can be opened.
  ///
  /// `[UTType]`. More special kinds, such as M4V, belong to them too.
  public static let kinds: [UTType] = [.mpeg4Movie, .quickTimeMovie]

  /// `progress` tells how far the opening is.
  ///
  /// `ProgressManager?`. It also counts the files. `nil` if nothing is being opened.
  public private(set) var progress: ProgressManager?

  /// `rejected` are the files that could not be added.
  ///
  /// `[RejectedFile]`. Stay here until the user has read about them, and the list is emptied.
  public var rejected: [RejectedFile] = []

  /// `files` are the files that were opened, and those that could not be.
  ///
  /// `[MediaReference.ID: FileState]`. Also those that are not a part of the project any more,
  /// because that can be undone.
  private var files: [MediaReference.ID: FileState] = [:]

  /// `project` is the project that gets the videos.
  ///
  /// `OverlayProject`. Changes only when files are open.
  private let project: OverlayProject

  /// `loader` opens the files.
  ///
  /// `VideoLoader`. Several at the same time.
  private let loader: VideoLoader

  /// `work` is what is going on.
  ///
  /// `Task<Void, Never>?`. The last one that was started. It waits for all others, and stops them
  /// if it is cancelled. `nil` if nothing is being opened.
  @ObservationIgnored private var work: Task<Void, Never>?

  /// `turn` tells tasks that are cancelled that something new has begun.
  ///
  /// `Int`. Grows with each task.
  @ObservationIgnored private var turn = 0

  /// `init(of:loader:)` prepares opening files.
  ///
  /// - Parameters:
  ///   - project: `OverlayProject`. The project that gets the videos.
  ///   - loader: `VideoLoader`. Opens the files. From a disk if it is left out.
  public init(of project: OverlayProject, loader: VideoLoader = VideoLoader()) {
    self.project = project
    self.loader = loader
  }

  /// `deinit` stops everything when the window is closed.
  deinit {
    work?.cancel()
  }

  /// `closedFiles` are the files of the project that cannot be used at the moment.
  ///
  /// `[MediaReference]`. Those that are missing or damaged, and those that nobody has tried yet.
  public var closedFiles: [MediaReference] {
    project.snapshot.files.filter { video(for: $0) == nil }
  }

  /// `missingFiles` are the files of the project that could not be opened.
  ///
  /// `[MediaReference]`. In the order of the project. Without those that the user did not want to
  /// open.
  public var missingFiles: [MediaReference] {
    closedFiles.filter { file in
      problem(with: file).map { $0 as? MediaError != .notOpened } == true
    }
  }

  /// `openPlaces` are the places of the videos that can be used.
  ///
  /// `Set<URL>`. The real ones, without links.
  private var openPlaces: Set<URL> {
    Set(project.snapshot.files.filter { video(for: $0) != nil }.map(\.place))
  }

  /// `video(for:)` gives the content of a file.
  ///
  /// - Parameter file: `MediaReference`. A file of the project.
  /// - Returns: `RecordedVideo?`. `nil` if it is not open.
  public func video(for file: MediaReference) -> RecordedVideo? {
    openFile(for: file)?.video
  }

  /// `opening(of:)` tells if a file is still the same open one as before.
  ///
  /// - Parameter file: `MediaReference`. A file of the project.
  /// - Returns: `UUID?`. Another one each time that the file is opened. `nil` if it is not open.
  public func opening(of file: MediaReference) -> UUID? {
    openFile(for: file)?.id
  }

  /// `isOpen(_:)` tells if a file was not closed since it was opened.
  ///
  /// - Parameter opening: `UUID`. What `opening(of:)` has given for it.
  /// - Returns: `Bool`. `true` also if its video is not a part of the project any more.
  public func isOpen(_ opening: UUID) -> Bool {
    files.values.contains { state in
      if case .open(let opened) = state { opened.id == opening } else { false }
    }
  }

  /// `openFile(for:)` finds a file that can be used.
  ///
  /// - Parameter file: `MediaReference`. A file of the project.
  /// - Returns: `OpenFile?`. `nil` if it is not open.
  private func openFile(for file: MediaReference) -> OpenFile? {
    guard case .open(let opened) = files[file.id] else { return nil }
    return opened
  }

  /// `problem(with:)` tells why a file is not open.
  ///
  /// - Parameter file: `MediaReference`. A file of the project.
  /// - Returns: `(any ExplainedError)?`. `nil` if it is open, or if nobody has tried yet.
  public func problem(with file: MediaReference) -> (any ExplainedError)? {
    guard case .closed(let error) = files[file.id] else { return nil }
    return error
  }

  /// `open()` opens the videos of the project that are not open yet.
  ///
  /// Each one can be used as soon as it is ready. A file that was moved is found again. Call this
  /// after a project was opened, and after an earlier version of it was restored.
  public func open() {
    project.relocate()
    open(closedFiles)
  }

  /// `retry()` tries the missing videos again.
  ///
  /// The user may have connected a disk, or put a file back.
  public func retry() {
    open(missingFiles)
  }

  /// `check()` finds out which videos cannot be read any more, and tries to open them again.
  ///
  /// Their disk may have been removed, or a file has become shorter. Then the user learns why the
  /// video cannot be used. Nobody waits for a disk that does not answer, because every file is
  /// looked at on its own.
  public func check() {
    for file in project.snapshot.files {
      guard let opened = openFile(for: file) else { continue }
      Task { [weak self] in
        guard await !opened.video.movie.file.isComplete(), self?.opening(of: file) == opened.id
        else { return }
        self?.files[file.id] = nil
        self?.open([file])
      }
    }
  }

  /// `letGo(of:)` closes all videos on a disk, so that it can be ejected.
  ///
  /// Also those that are not a part of the project any more. A video that is just being opened is
  /// not closed, so call this again until the disk is free. When the disk is back, `retry()` opens
  /// them again.
  ///
  /// - Parameter disk: `Disk`. The user wants to eject it.
  public func letGo(of disk: Disk) {
    for (id, state) in files {
      guard case .open(let opened) = state, opened.video.movie.file.disk == disk else { continue }
      files[id] = .closed(MediaError.ejected)
    }
  }

  /// `add(_:)` opens videos, and then puts them at the end of the project.
  ///
  /// They are sorted by name, and all of them can be removed again in one step. The parts of a long
  /// recording are joined, also with those that are in the project already. Videos that the project
  /// has are not added again, but missing ones come back. If something is being opened already,
  /// this waits until that is done.
  ///
  /// - Parameter places: `[URL]`. Files, and folders in which to look for videos.
  public func add(_ places: [URL]) {
    open(places, for: nil)
  }

  /// `locate(_:at:)` looks for missing videos at a place that the user has chosen.
  ///
  /// All missing videos are looked for, so that the user has to show a folder only once. They are
  /// recognized by their content. If the user has chosen another video, it takes the place of the
  /// missing one, and this can be undone.
  ///
  /// - Parameters:
  ///   - file: `MediaReference`. The video that the user misses.
  ///   - place: `URL`. A file, or a folder in which to look.
  public func locate(_ file: MediaReference, at place: URL) {
    open([place], for: file)
  }

  /// `cancel()` stops opening files.
  ///
  /// Nothing is added then, not even the videos that are open already.
  public func cancel() {
    work?.cancel()
    for file in closedFiles where files[file.id] == nil {
      files[file.id] = .closed(MediaError.notOpened)
    }
    endTurn(turn)
  }

  /// `open(_:)` opens files that belong to the project.
  ///
  /// - Parameter closed: `[MediaReference]`. The files. Nothing happens if there are none.
  private func open(_ closed: [MediaReference]) {
    guard !closed.isEmpty else { return }
    enqueue { [weak self, loader] progress in
      let found = await Self.find(closed)
      let files = Dictionary(grouping: zip(closed, found)) { $1?.place ?? $0.place }
      await loader.load(Array(files.keys), progress: progress) { loaded in
        for (file, found) in files[loaded.place] ?? [] {
          await self?.settle(file, found, loaded.result)
        }
      }
    }
  }

  /// `find(_:)` looks for files, and does not hold up the interface meanwhile.
  ///
  /// - Parameter files: `[MediaReference]`. Files of a project that was saved.
  /// - Returns: `[FileBookmark.FoundFile?]`. Where each file is, and the right to read it. `nil`
  ///   for those that macOS does not find.
  @concurrent private nonisolated static func find(
    _ files: [MediaReference]
  ) async -> [FileBookmark.FoundFile?] {
    var found: [FileBookmark.FoundFile?] = []
    for file in files { found.append(await file.bookmark?.find()) }
    return found
  }

  /// `settle(_:_:_:)` notes what has come out of a file that belongs to the project.
  ///
  /// - Parameters:
  ///   - file: `MediaReference`. The file.
  ///   - found: `FileBookmark.FoundFile?`. Where macOS has found it. `nil` if it was looked for at
  ///     the old place.
  ///   - result: `Result<RecordedVideo, MovieError>`. What there is.
  private func settle(
    _ file: MediaReference, _ found: FileBookmark.FoundFile?,
    _ result: Result<RecordedVideo, MovieError>
  ) async {
    switch result {
    case .success(let video) where video.movie.identity == file.identity:
      files[file.id] = .open(OpenFile(video: video, access: found.map { [$0.access] } ?? []))
      if let found, found.isOutdated {
        project.relocate([
          file.moved(to: found.place, bookmark: await FileBookmark(found.place))
        ])
      }
    case .success: files[file.id] = .closed(MediaError.otherVideo)
    case .failure(let error): files[file.id] = .closed(error)
    }
  }

  /// `open(_:for:)` opens what the user has pointed to.
  ///
  /// - Parameters:
  ///   - places: `[URL]`. Files, and folders in which to look for videos.
  ///   - wanted: `MediaReference?`. The missing video that the user looks for. Only missing ones
  ///     are then taken from folders. `nil` if the user wants to add videos.
  private func open(_ places: [URL], for wanted: MediaReference?) {
    let access = places.map { FileAccess(to: $0) }
    enqueue { [weak self, loader] progress in
      guard let closed = self?.closedFiles, let known = self?.openPlaces else { return }
      let sizes = wanted.map { _ in Set(closed.map(\.identity.size)) }
      let findings = await FileSearch(Self.kinds).files(in: places, ofSizes: sizes)
      var arrivals: [URL: Result<Arrival, MovieError>] = [:]
      await loader.load(
        findings.files.filter { !known.contains($0) }, progress: progress
      ) { loaded in
        let bookmark = await FileBookmark(loaded.place)
        arrivals[loaded.place] = loaded.result.map { video in
          let file = MediaReference(
            loaded.place, bookmark: bookmark, identity: video.movie.identity)
          return Arrival(file: file, video: video)
        }
      }
      guard !Task.isCancelled else { return }
      self?.finish(findings, arrivals, chosen: places, access: access, wanted: wanted)
    }
  }

  /// `enqueue(_:)` does something as soon as everything before it is done.
  ///
  /// - Parameter work: `(consuming Subprogress) async -> Void`. Opens files, and tells how far it
  ///   is. It ends early if it is cancelled.
  private func enqueue(_ work: @escaping @MainActor (consuming Subprogress) async -> Void) {
    let progress = progress ?? ProgressManager(totalCount: 0)
    progress.setCounts { $1 = ($1 ?? 0) + 1 }
    self.progress = progress
    turn += 1
    self.work = Task { [weak self, turn, previous = self.work] in
      await withTaskCancellationHandler {
        await previous?.value
      } onCancel: {
        previous?.cancel()
      }
      await work(progress.subprogress(assigningCount: 1))
      if !Task.isCancelled { self?.endTurn(turn) }
    }
  }

  /// `endTurn(_:)` tells the interface that nothing is being opened any more.
  ///
  /// - Parameter turn: `Int`. The task that has ended. If another one was started after it, there
  ///   is still something to do.
  private func endTurn(_ turn: Int) {
    guard turn == self.turn else { return }
    progress = nil
    work = nil
  }

  /// `finish(_:_:chosen:access:wanted:)` decides what happens to videos that were opened.
  ///
  /// - Parameters:
  ///   - findings: `FileSearch.Findings`. What was found.
  ///   - arrivals: `[URL: Result<Arrival, MovieError>]`. What came out of each file that was not
  ///     open before.
  ///   - chosen: `[URL]`. What the user has chosen.
  ///   - access: `[FileAccess]`. The rights to read all of it.
  ///   - wanted: `MediaReference?`. The missing video that the user looks for. `nil` if the user
  ///     wants to add videos.
  private func finish(
    _ findings: FileSearch.Findings, _ arrivals: [URL: Result<Arrival, MovieError>],
    chosen: [URL], access: [FileAccess], wanted: MediaReference?
  ) {
    var rejected = findings.problems.sorted { $0.key.path() < $1.key.path() }.map { folder, error in
      RejectedFile(place: folder, error: error == .forbidden ? MediaError.closedFolder : error)
    }
    let missing = Dictionary(grouping: closedFiles, by: \.identity)
    var known = Set(project.snapshot.files.map(\.identity)).subtracting(missing.keys)
    var found: [MediaReference] = []
    var new: [MediaReference] = []
    for place in findings.files {
      switch arrivals[place] {
      case .success(let arrival) where arrival.video.pictures != nil:
        guard known.insert(arrival.file.identity).inserted else { continue }
        if let files = missing[arrival.file.identity] {
          found += files.map { $0.moved(to: place, bookmark: arrival.file.bookmark) }
          for file in files {
            self.files[file.id] = .open(OpenFile(video: arrival.video, access: access))
          }
        } else if wanted == nil || findings.chosen.contains(place) {
          new.append(arrival.file)
          files[arrival.file.id] = .open(OpenFile(video: arrival.video, access: access))
        }
      case .success: rejected.append(RejectedFile(place: place, error: MediaError.noPictures))
      case .failure(let error): rejected.append(RejectedFile(place: place, error: error))
      case nil: break
      }
    }
    if found.isEmpty, new.isEmpty, rejected.isEmpty {
      let isKnown = !(wanted == nil ? findings.files.isEmpty : findings.chosen.isEmpty)
      rejected = (isKnown ? findings.files : chosen).map { place in
        let error: MediaError = wanted == nil ? .noVideos : .noMissingVideos
        return RejectedFile(place: place, error: isKnown ? .alreadyAdded : error)
      }
    }
    self.rejected += rejected
    project.relocate(found)
    if let wanted, let file = new.first {
      project.change(.replaceVideo) { $0.replace([wanted.id: file]) }
    } else {
      let followers = followers(of: new)
      project.change(.addVideos(count: new.count)) { $0.add(new, followers: followers) }
    }
  }

  /// `followers(of:)` finds the files that are the next part of a recording.
  ///
  /// - Parameter new: `[MediaReference]`. Files that are open, but not in the project yet.
  /// - Returns: `[MediaReference.ID: MediaReference.ID]`. The next part, by the file before it. All
  ///   open files of the project are compared too.
  private func followers(of new: [MediaReference]) -> [MediaReference.ID: MediaReference.ID] {
    var files: [MediaReference.ID] = []
    var chapters: [Chapter] = []
    for file in project.snapshot.files + new {
      guard let video = video(for: file) else { continue }
      files.append(file.id)
      chapters.append(Chapter(video, at: file.place))
    }
    let pairs = Chapter.followers(in: chapters).map { (files[$0], files[$1]) }
    return Dictionary(uniqueKeysWithValues: pairs)
  }
}
