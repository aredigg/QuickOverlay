// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `ProjectSnapshot` is everything that a project holds at one moment.
///
/// ## Purpose
///
/// Saving, preview and export work with a copy that nobody changes. The user can go on with the
/// project meanwhile.
public struct ProjectSnapshot: Codable, Equatable, Sendable {
  /// `clips` are the recordings.
  ///
  /// `[ProjectClip]`. In the order in which they are played. Each file is there only once.
  public var clips: [ProjectClip] = []

  /// `items` are on all videos.
  ///
  /// `[OverlayItem]`. From back to front. A new project has a speed dial, so that the user sees at
  /// once what the app does.
  public var items: [OverlayItem] {
    get { storedItems ?? [.speedDial] }
    set { storedItems = newValue }
  }

  /// `storedItems` are the items as they are in the file.
  ///
  /// `[OverlayItem]?`. `nil` only in a project of the first versions of the app. They showed a
  /// speed dial without storing it.
  private var storedItems: [OverlayItem]? = [.speedDial]

  /// `gridCells` is how many cells of the grid the shorter side of a picture has.
  ///
  /// `Int?`. `nil` for ``PlacementGrid/standard``.
  public var gridCells: Int?

  /// `seen` stands for the recording that the user has seen last.
  ///
  /// `ProjectClip.ID?`. `nil` if it is the first one.
  public internal(set) var seen: ProjectClip.ID?

  /// `CodingKeys` are the names in the file.
  ///
  /// ## Purpose
  ///
  /// People can read the file, so they should not find names there that only matter in the code.
  private enum CodingKeys: String, CodingKey {
    /// `clips` stands for the recordings.
    case clips

    /// `storedItems` stands for the items.
    case storedItems = "items"

    /// `gridCells` stands for the grid.
    case gridCells

    /// `seen` stands for the recording that was seen last.
    case seen
  }

  /// `init()` creates an empty project.
  public init() {}

  /// `files` are the files of all recordings.
  ///
  /// `[MediaReference]`. In the order in which they are played.
  var files: [MediaReference] { clips.flatMap(\.files) }

  /// `isPossible` tells if the app can have made this project.
  ///
  /// `Bool`. `false` if a recording has no file, if what is marked in it ends before it begins, if
  /// two parts have the same identifier, or if an
  /// item has a size that cannot be drawn. The rest of the app relies on this.
  var isPossible: Bool {
    let ids = clips.map(\.id) + files.map(\.id) + items.map(\.id)
    return Set(ids).count == ids.count
      && clips.allSatisfy { !$0.files.isEmpty && $0.part?.isPossible != false }
      && items.allSatisfy(\.isPossible)
  }

  /// `add(_:followers:)` puts new files at the end, or into the recording that they belong to.
  ///
  /// A recording that was there before keeps its place. Two of them only become one if a new file
  /// is exactly between them, because the user may have divided them on purpose. What was marked in
  /// a recording is forgotten if something is put before it, because all times are others then.
  ///
  /// - Parameters:
  ///   - new: `[MediaReference]`. The new files.
  ///   - followers: `[MediaReference.ID: MediaReference.ID]`. The files that are the next part of
  ///     another one, by the one before them. Also of files that the project has already.
  mutating func add(
    _ new: [MediaReference], followers: [MediaReference.ID: MediaReference.ID]
  ) {
    let isNew = Set(new.map(\.id)).contains
    var recordings = clips + new.map(ProjectClip.init)
    var starts: [MediaReference.ID: Int] = [:]
    var ends: [MediaReference.ID: Int] = [:]
    for (place, recording) in recordings.enumerated() {
      if let first = recording.files.first, let last = recording.files.last {
        (starts[first.id], ends[last.id]) = (place, place)
      }
    }
    for file in recordings.flatMap(\.files) {
      guard let next = followers[file.id], isNew(file.id) || isNew(next),
        let first = ends[file.id], let second = starts[next], first != second
      else { continue }
      let files = recordings[first].files + recordings[second].files
      let isOnlySecondOld = first >= clips.count && second < clips.count
      let (kept, gone) = isOnlySecondOld ? (second, first) : (first, second)
      recordings[kept].files = files
      if isOnlySecondOld { recordings[kept].part = nil }
      recordings[gone].files = []
      (starts[files[0].id], ends[files[files.count - 1].id]) = (kept, kept)
    }
    clips = recordings.filter { !$0.files.isEmpty }
  }

  /// `join(_:)` makes one recording of several.
  ///
  /// It takes the place of the first one, and stands for it from now on. The files are played in
  /// the same order as before.
  ///
  /// - Parameter ids: `Set<ProjectClip.ID>`. The recordings. Nothing happens if there is only one.
  public mutating func join(_ ids: Set<ProjectClip.ID>) {
    let parts = clips.filter { ids.contains($0.id) }
    guard var joined = parts.first else { return }
    joined.files = parts.flatMap(\.files)
    clips = clips.compactMap { clip in
      guard ids.contains(clip.id) else { return clip }
      return clip.id == joined.id ? joined : nil
    }
  }

  /// `split(_:)` makes a recording of each file.
  ///
  /// The first file goes on standing for the recording that it was in. What was marked in the
  /// recording is forgotten, because it can lie in several files.
  ///
  /// - Parameter ids: `Set<ProjectClip.ID>`. The recordings that are divided. Nothing happens to
  ///   those with only one file.
  public mutating func split(_ ids: Set<ProjectClip.ID>) {
    clips = clips.flatMap { clip in
      guard ids.contains(clip.id), clip.files.count > 1 else { return [clip] }
      var first = clip
      first.part = nil
      first.files = Array(clip.files.prefix(1))
      return [first] + clip.files.dropFirst().map(ProjectClip.init)
    }
  }

  /// `keepPlaces(of:)` takes over what was seen last, and where.
  ///
  /// - Parameter other: `ProjectSnapshot`. The same project at another moment. What it does not
  ///   have stays as it is.
  mutating func keepPlaces(of other: ProjectSnapshot) {
    let others = Dictionary(other.clips.map { ($0.id, $0) }) { first, _ in first }
    for index in clips.indices {
      if let clip = others[clips[index].id] { clips[index].place = clip.place }
    }
    seen = other.seen
  }

  /// `replace(_:)` exchanges files.
  ///
  /// Everything else about the recordings stays as it is.
  ///
  /// - Parameter files: `[MediaReference.ID: MediaReference]`. The new files, by the ones that they
  ///   replace.
  mutating func replace(_ files: [MediaReference.ID: MediaReference]) {
    clips = clips.map { clip in
      var clip = clip
      clip.files = clip.files.map { files[$0.id] ?? $0 }
      return clip
    }
  }
}
