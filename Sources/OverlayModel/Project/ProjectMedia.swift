// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
public import MovieContainer
public import Observation
import OverlayFoundation
public import Telemetry
public import UniformTypeIdentifiers

/// `ProjectMedia` holds the open videos of a project.
///
/// ## Purpose
///
/// The project only knows where its videos are. This opens them in the background, keeps them open,
/// and tells how far it is, so that the interface never waits for a disk.
@Observable @MainActor public final class ProjectMedia {
  /// `OpenFile` is a video that is open.
  ///
  /// ## Purpose
  ///
  /// The right to read a file must last as long as the file is used.
  private struct OpenFile {
    /// `video` is the content.
    ///
    /// `RecordedVideo`. With its telemetry.
    let video: RecordedVideo

    /// `access` are the rights that were needed to open it.
    ///
    /// `[FileAccess]`. For everything that was chosen together with this file.
    let access: [FileAccess]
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
  /// `[MediaReference.ID: Result<OpenFile, MovieError>]`. Also those that are not a part of the
  /// project any more, because that can be undone.
  private var files: [MediaReference.ID: Result<OpenFile, MovieError>] = [:]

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

  /// `video(for:)` gives the content of a file.
  ///
  /// - Parameter file: `MediaReference`. A file of the project.
  /// - Returns: `RecordedVideo?`. `nil` if it is not open.
  public func video(for file: MediaReference) -> RecordedVideo? {
    try? files[file.id]?.get().video
  }

  /// `problem(with:)` tells why a file is not open.
  ///
  /// - Parameter file: `MediaReference`. A file of the project.
  /// - Returns: `MovieError?`. `nil` if it is open, or if nobody has tried yet.
  public func problem(with file: MediaReference) -> MovieError? {
    guard case .failure(let error) = files[file.id] else { return nil }
    return error
  }

  /// `open()` opens the videos of the project that are not open yet.
  ///
  /// Each one can be used as soon as it is ready. A file that was moved is found again.
  public func open() {
    let closed = project.snapshot.clips.flatMap(\.files).filter { video(for: $0) == nil }
    guard !closed.isEmpty else { return }
    enqueue { [weak self, loader] progress in
      let found = await Self.find(closed)
      self?.project.relocate(found.map(\.file))
      let files = Dictionary(grouping: found, by: \.file.place)
      await loader.load(Array(files.keys), progress: progress) { loaded in
        for (file, access) in files[loaded.place] ?? [] {
          self?.files[file.id] = loaded.result.map { video in
            OpenFile(video: video, access: access.map { [$0] } ?? [])
          }
        }
      }
    }
  }

  /// `add(_:)` opens videos, and then puts them at the end of the project.
  ///
  /// They are sorted by name, and all of them can be removed again in one step. Videos that the
  /// project already has are not added again. If something is being opened already, this waits
  /// until that is done.
  ///
  /// - Parameter places: `[URL]`. Files, and folders in which to look for videos.
  public func add(_ places: [URL]) {
    let access = places.map { FileAccess(to: $0) }
    enqueue { [weak self, loader] progress in
      let findings = await FileSearch(Self.kinds).files(in: places)
      guard let known = self?.places else { return }
      var results: [URL: Result<RecordedVideo, MovieError>] = [:]
      var bookmarks: [URL: FileBookmark] = [:]
      await loader.load(
        findings.files.filter { !known.contains($0) }, progress: progress
      ) { loaded in
        results[loaded.place] = loaded.result
        bookmarks[loaded.place] = await FileBookmark(loaded.place)
      }
      guard !Task.isCancelled else { return }
      self?.finish(findings, results, bookmarks, chosen: places, access: access)
    }
  }

  /// `cancel()` stops opening files.
  ///
  /// Nothing is added then, not even the videos that are open already.
  public func cancel() {
    work?.cancel()
    endTurn(turn)
  }

  /// `places` are the places of all videos in the project.
  ///
  /// `Set<URL>`. The real ones, without links.
  private var places: Set<URL> {
    Set(project.snapshot.clips.flatMap(\.files).map(\.place))
  }

  /// `find(_:)` looks for files, and does not hold up the interface meanwhile.
  ///
  /// - Parameter files: `[MediaReference]`. Files of a project that was saved.
  /// - Returns: `[(file: MediaReference, access: FileAccess?)]`. The same files with their present
  ///   places, and the rights to read them.
  @concurrent private nonisolated static func find(
    _ files: [MediaReference]
  ) async -> [(file: MediaReference, access: FileAccess?)] {
    var found: [(file: MediaReference, access: FileAccess?)] = []
    for file in files { found.append(await file.find()) }
    return found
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

  /// `finish(_:_:_:chosen:access:)` puts open files into the project.
  ///
  /// - Parameters:
  ///   - findings: `FileSearch.Findings`. What was found in the folders.
  ///   - results: `[URL: Result<RecordedVideo, MovieError>]`. What came out of each file that is
  ///     new.
  ///   - bookmarks: `[URL: FileBookmark]`. Find the files again later.
  ///   - chosen: `[URL]`. What the user has chosen.
  ///   - access: `[FileAccess]`. The rights to read all of it.
  private func finish(
    _ findings: FileSearch.Findings, _ results: [URL: Result<RecordedVideo, MovieError>],
    _ bookmarks: [URL: FileBookmark], chosen: [URL], access: [FileAccess]
  ) {
    var clips: [ProjectClip] = []
    var rejected = findings.problems.sorted { $0.key.path() < $1.key.path() }.map { folder, error in
      RejectedFile(place: folder, error: error == .forbidden ? MediaError.closedFolder : error)
    }
    for place in findings.files {
      switch results[place] {
      case .success(let video) where video.movie.tracks.contains { $0.picture != nil }:
        let file = MediaReference(place, bookmark: bookmarks[place])
        files[file.id] = .success(OpenFile(video: video, access: access))
        clips.append(ProjectClip(file))
      case .success: rejected.append(RejectedFile(place: place, error: MediaError.noPictures))
      case .failure(let error): rejected.append(RejectedFile(place: place, error: error))
      case nil: break
      }
    }
    if clips.isEmpty, rejected.isEmpty {
      let isEmpty = findings.files.isEmpty
      rejected = (isEmpty ? chosen : findings.files).map {
        RejectedFile(place: $0, error: isEmpty ? MediaError.noVideos : .alreadyAdded)
      }
    }
    self.rejected += rejected
    project.change(.addVideos(count: clips.count)) { $0.clips += clips }
  }
}
