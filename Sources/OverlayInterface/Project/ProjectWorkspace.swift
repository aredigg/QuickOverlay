// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
public import Observation
public import OverlayFoundation
public import OverlayModel
import OverlayRendering
import SwiftUI
public import Telemetry

/// `ProjectWorkspace` is everything that belongs to one window.
///
/// ## Purpose
///
/// The menu bar, the document and the views all work with the same project. This brings its parts
/// together, on the Mac as well as on an iPad.
@Observable @MainActor public final class ProjectWorkspace {
  /// `project` is what the user works on.
  ///
  /// `OverlayProject`. A new one is empty.
  public let project: OverlayProject

  /// `media` holds the open videos of the project.
  ///
  /// `ProjectMedia`. Adds new ones too.
  public let media: ProjectMedia

  /// `preview` shows one of the recordings.
  ///
  /// `ProjectPreview`. Which one it is depends on the selection.
  public let preview: ProjectPreview

  /// `playback` plays this recording.
  ///
  /// `Playback`. What the keys and buttons do.
  public let playback: Playback

  /// `timeline` shows the whole recording below the video.
  ///
  /// `Timeline`. What the user sees of it.
  public let timeline: Timeline

  /// `editor` lets the user work with the items on the video.
  ///
  /// `ItemEditor`. Knows which of them are selected.
  let editor: ItemEditor

  /// `painter` draws the pictures in the library.
  ///
  /// `ItemPainter`. One for all of them.
  let painter = ItemPainter()

  /// `chosenTemplate` is the item that is selected in the library.
  ///
  /// `ItemTemplate?`. Return adds it. `nil` if there is none.
  var chosenTemplate: ItemTemplate?

  /// `isChoosingVideos` tells whether the panel with files is open.
  ///
  /// `Bool`. The panel itself sets it back when it is closed.
  public internal(set) var isChoosingVideos = false

  /// `isInformationShown` tells whether the panel beside the video is there.
  ///
  /// `Bool`. Each window has its own. The app remembers the last choice for new windows.
  public internal(set) var isInformationShown: Bool {
    didSet { UserDefaults.standard.set(isInformationShown, forKey: Self.informationKey) }
  }

  /// `placement` is how items are placed from now on.
  ///
  /// `PlacementMode`. The same as in the toolbar.
  public var placement: PlacementMode {
    get { editor.mode }
    set { editor.mode = newValue }
  }

  /// `areGuidesShown` tells if lines on the video help to place items.
  ///
  /// `Bool`. The app remembers it. The finished video never has them.
  public var areGuidesShown: Bool {
    didSet { UserDefaults.standard.set(areGuidesShown, forKey: Self.guidesKey) }
  }

  /// `guidesKey` is the name under which `areGuidesShown` is stored.
  ///
  /// `String`. In the settings of the app.
  private static let guidesKey = "areGuidesShown"

  /// `informationKey` is the name under which this choice is stored.
  ///
  /// `String`. In the settings of the app.
  private static let informationKey = "isInformationShown"

  /// `wanted` is the missing video that the user looks for in the panel with files.
  ///
  /// `MediaReference?`. `nil` if the user chooses videos to add.
  private(set) var wanted: MediaReference?

  /// `selection` are the recordings that the user has selected in the list.
  ///
  /// `Set<ProjectClip.ID>`. Can contain some that are not in the project any more. If the user
  /// brings them back, they are selected again.
  public var selection: Set<ProjectClip.ID> = []

  /// `selected` is what the commands in the menu bar work with.
  ///
  /// `ClipSelection`. Empty if nothing is selected.
  public var selected: ClipSelection { ClipSelection(selection, in: self) }

  /// `isExpectingFiles` tells whether something was dropped on the window that is not here yet.
  ///
  /// `Bool`. macOS hands over the files a moment after the drop.
  var isExpectingFiles = false

  /// `init(_:loader:)` creates a workspace for a project.
  ///
  /// - Parameters:
  ///   - project: `OverlayProject`. A new one, or one that was saved.
  ///   - loader: `VideoLoader`. Opens the videos. Leave it out, except in tests.
  public init(_ project: OverlayProject, loader: VideoLoader = VideoLoader()) {
    self.project = project
    isInformationShown = UserDefaults.standard.object(forKey: Self.informationKey) as? Bool ?? true
    editor = ItemEditor(of: project)
    areGuidesShown = UserDefaults.standard.bool(forKey: Self.guidesKey)
    media = ProjectMedia(of: project, loader: loader)
    preview = ProjectPreview(of: media, in: project)
    playback = Playback(of: preview)
    timeline = Timeline(of: playback)
  }

  /// `shown` is the recording that shall be seen.
  ///
  /// `ProjectClip?`. One of those that are selected, or one of all if none is. The one that is seen
  /// already stays if it is among them, and so does the one that was seen when the project was
  /// closed. Otherwise, it is the first. `nil` if the project is empty.
  var shown: ProjectClip? {
    let candidates = selected.isEmpty ? project.snapshot.clips : selected.clips
    let seen = preview.clip ?? project.snapshot.seen
    return candidates.first { $0.id == seen } ?? candidates.first
  }

  /// `switchInformation()` shows or hides the panel beside the video.
  ///
  /// It happens at once. While a panel slides, SwiftUI still tells about the time before, and that
  /// would undo a second press of the key within a quarter of a second.
  public func switchInformation() {
    var change = Transaction(animation: nil)
    change.disablesAnimations = true
    withTransaction(change) { isInformationShown.toggle() }
  }

  /// `shownVideo` is what the files of this recording contain.
  ///
  /// `JoinedVideo?`. `nil` if there is no recording, or if one of its files is not open.
  var shownVideo: JoinedVideo? {
    guard let shown else { return nil }
    let videos = shown.files.compactMap(media.video)
    return videos.count == shown.files.count ? JoinedVideo(videos) : nil
  }

  /// `shownTelemetry` is what is read from this recording.
  ///
  /// `TelemetryReading?`. `nil` while another recording is still seen, and if it cannot be opened.
  var shownTelemetry: TelemetryReading? {
    preview.visible.flatMap { $0.request.clip == shown?.id ? $0.telemetry : nil }
  }

  /// `request` tells when this recording must be opened again.
  ///
  /// `ProjectPreview.Request`. Changes when another recording shall be seen, and when one of its
  /// files has been opened.
  var request: ProjectPreview.Request { preview.request(for: shown) }

  /// `isUnused` tells whether there is nothing in the project yet.
  ///
  /// `Bool`. `false` also while the first videos are being opened, and as soon as they are dropped.
  public var isUnused: Bool {
    project.snapshot.clips.isEmpty && media.progress == nil && !isExpectingFiles
  }

  /// `chooseVideos(for:)` opens the panel with files.
  ///
  /// Nothing happens if it is open already.
  ///
  /// - Parameter wanted: `MediaReference?`. A missing video, whose place the user wants to show.
  ///   The user adds videos if it is left out.
  public func chooseVideos(for wanted: MediaReference? = nil) {
    guard !isChoosingVideos else { return }
    self.wanted = wanted
    isChoosingVideos = true
  }

  /// `use(_:)` does what the panel with files was opened for.
  ///
  /// - Parameter places: `[URL]`. What the user has chosen. Only one place if a video is missing.
  func use(_ places: [URL]) {
    guard let wanted, let place = places.first else {
      add(places)
      return
    }
    media.locate(wanted, at: place)
  }

  /// `add(_:)` adds videos to the project, as soon as they are open.
  ///
  /// - Parameter places: `[URL]`. Files, and folders in which to look for videos.
  public func add(_ places: [URL]) {
    isExpectingFiles = false
    media.add(places)
  }

  /// `notePlace()` lets the project remember which picture is seen now.
  ///
  /// Do this before the project is saved.
  public func notePlace() { preview.notePlace() }

  /// `letGo(of:)` closes all files on a disk, so that it can be ejected.
  ///
  /// The recording that is seen stops. It comes back to the same place together with the disk.
  ///
  /// - Parameter disk: `Disk`. The user wants to eject it.
  public func letGo(of disk: Disk) {
    media.letGo(of: disk)
    preview.letGo()
  }

  /// `space` is the width and height of the picture that is seen.
  ///
  /// `SIMD2<Double>`. In units of the overlay. That of a normal video if none is seen.
  var space: SIMD2<Double> { preview.visible?.size.space ?? [1920, 1080] }

  /// `areArrowsForItems` tells if the arrow keys move items.
  ///
  /// `Bool`. Otherwise, they step through the pictures of the video.
  public var areArrowsForItems: Bool { editor.needsArrows }

  /// `selectedItems` is what the commands for items work with.
  ///
  /// `ItemSelection`. Empty if no item is selected.
  public var selectedItems: ItemSelection { ItemSelection(editor.selection, in: self) }

  /// `add(_:)` puts an item of the library on the videos, where there is room for it.
  ///
  /// - Parameter template: `ItemTemplate`. The item.
  func add(_ template: ItemTemplate) {
    let layout = project.layout(in: space)
    let item = OverlayItem(template, beside: project.items, in: layout, as: editor.mode)
    add(item, to: project.items + [item])
  }

  /// `add(_:at:in:)` puts an item of the library on the videos.
  ///
  /// - Parameters:
  ///   - template: `ItemTemplate`. The item.
  ///   - point: `SIMD2<Double>`. Where its middle shall be, from the top left corner of the
  ///     picture.
  ///   - space: `SIMD2<Double>`. The width and height of the picture, in units of the overlay.
  func add(_ template: ItemTemplate, at point: SIMD2<Double>, in space: SIMD2<Double>) {
    let (item, layout) = (OverlayItem(template, at: point, in: space), project.layout(in: space))
    let frame = ItemFrame(around: item.place.point(in: space), size: item.size)
    let items = project.items + [item.placed(at: frame, in: layout, as: editor.mode)]
    add(
      item, to: editor.mode == .position ? items.stacking([item.id], at: point, in: space) : items)
  }

  /// `add(_:to:)` puts an item on the videos, and selects it.
  ///
  /// - Parameters:
  ///   - item: `OverlayItem`. The new item.
  ///   - items: `[OverlayItem]`. All items together with the new one, from back to front.
  private func add(_ item: OverlayItem, to items: [OverlayItem]) {
    project.change(.addItem(name: String(localized: item.template.name))) { $0.items = items }
    editor.selection = [item.id]
  }

  /// `moveClips(at:to:)` changes the order in which the recordings are played.
  ///
  /// - Parameters:
  ///   - places: `RangeSet<Int>`. Where the recordings are now. They will be next to each other.
  ///   - target: `Int`. The place before which they will be. For the end, it is the number of all
  ///     recordings.
  func moveClips(at places: RangeSet<Int>, to target: Int) {
    let count = project.snapshot.clips[places].count
    project.change(.moveVideos(count: count)) { $0.clips.moveSubranges(places, to: target) }
  }
}
