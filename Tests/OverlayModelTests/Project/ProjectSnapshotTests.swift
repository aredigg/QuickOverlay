// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MovieContainer
import OverlayFoundation
import TestSupport
import Testing

@testable import OverlayModel

/// `ProjectSnapshotTests` guards that files are always in the right recording, and that nothing
/// happens to the others.
@Suite struct ProjectSnapshotTests {
  /// `file(_:)` invents a file.
  ///
  /// - Parameter name: `String`. Its name.
  /// - Returns: `MediaReference`. The file.
  private func file(_ name: String) -> MediaReference {
    MediaReference(
      URL(filePath: "/videos/\(name)"), bookmark: nil,
      identity: MovieIdentity(size: 1, fingerprint: Data(name.utf8)))
  }

  /// `clip(_:)` invents a recording.
  ///
  /// - Parameter names: `[String]`. The names of its files. Never empty.
  /// - Returns: `ProjectClip`. The recording.
  private func clip(_ names: [String]) -> ProjectClip {
    let files = names.map(file)
    var clip = ProjectClip(files[0])
    clip.files = files
    return clip
  }

  /// `add(_:to:with:)` adds files to a project.
  ///
  /// - Parameters:
  ///   - new: `[String]`. The names of the new files.
  ///   - clips: `[ProjectClip]`. The recordings that the project has already.
  ///   - links: `[(String, String)]`. The files that belong together, each with the next one.
  /// - Returns: `[ProjectClip]`. All recordings afterwards.
  private func add(
    _ new: [String], to clips: [ProjectClip], with links: [(String, String)]
  ) -> [ProjectClip] {
    var project = ProjectSnapshot()
    project.clips = clips
    let new = new.map(file)
    let ids = Dictionary(
      uniqueKeysWithValues: (project.files + new).map { ($0.place.lastPathComponent, $0.id) })
    let followers = links.compactMap { first, second in
      ids[first].flatMap { first in ids[second].map { (first, $0) } }
    }
    project.add(new, followers: Dictionary(followers) { first, _ in first })
    return project.clips
  }

  /// `names(_:)` lists files by their names.
  ///
  /// - Parameter clips: `[ProjectClip]`. Some recordings.
  /// - Returns: `[[String]]`. The names of the files of each recording.
  private func names(_ clips: [ProjectClip]) -> [[String]] {
    clips.map { $0.files.map(\.place.lastPathComponent) }
  }

  /// `newPartsFindTheirRecording()` fails if a part of a recording is added at the wrong end, or if
  /// a recording moves in the list or loses everything that was done with it.
  ///
  /// The new files come before, between and after those that the project has already.
  @Test func newPartsFindTheirRecording() {
    let old = [clip(["x"]), clip(["2"]), clip(["5", "6"])]
    let clips = add(
      ["1", "3", "4", "7", "y"], to: old,
      with: [("4", "5"), ("1", "2"), ("6", "7"), ("3", "4"), ("2", "3")])
    #expect(names(clips) == [["x"], ["1", "2", "3", "4", "5", "6", "7"], ["y"]])
    #expect(clips.prefix(2).map(\.id) == old.prefix(2).map(\.id))
  }

  /// `theUserHasTheLastWord()` fails if recordings that the user has divided grow together again
  /// when a file is added, or if a file is pushed into the middle of a recording.
  @Test func theUserHasTheLastWord() {
    let divided = add(
      ["3"], to: [clip(["1"]), clip(["2"])], with: [("1", "2"), ("2", "3")])
    #expect(names(divided) == [["1"], ["2", "3"]])
    let edited = add(["2"], to: [clip(["1", "x"])], with: [("1", "2")])
    #expect(names(edited) == [["1", "x"], ["2"]])
  }

  /// `recordingsCanBeJoinedAndSplit()` fails if a file gets lost or changes its place, or if a
  /// recording that nobody has selected is touched.
  ///
  /// Everything that was done with a recording belongs to its identifier, so the first part keeps
  /// it.
  @Test func recordingsCanBeJoinedAndSplit() {
    let old = [clip(["a"]), clip(["1", "2"]), clip(["b"]), clip(["3"]), clip(["c", "d"])]
    var project = ProjectSnapshot()
    project.clips = old
    project.join([old[3].id, old[1].id])
    #expect(names(project.clips) == [["a"], ["1", "2", "3"], ["b"], ["c", "d"]])
    #expect(project.clips.map(\.id) == [0, 1, 2, 4].map { old[$0].id })
    project.split([old[1].id, old[2].id])
    #expect(names(project.clips) == [["a"], ["1"], ["2"], ["3"], ["b"], ["c", "d"]])
    #expect([0, 1, 4, 5].map { project.clips[$0].id } == [0, 1, 2, 4].map { old[$0].id })
    #expect(project.isPossible)
  }

  /// `marksStayAtTheirPictures()` fails if something else would be exported than the user has
  /// marked, because files were added, joined or divided.
  @Test func marksStayAtTheirPictures() {
    var part = ChosenPart()
    part.begin(at: VideoTime(nanoseconds: 5))
    var marked = clip(["2"])
    marked.part = part
    #expect(add(["3"], to: [marked], with: [("2", "3")]).map(\.part) == [part])
    #expect(add(["1"], to: [marked], with: [("1", "2")]).map(\.part) == [nil])
    var project = ProjectSnapshot()
    project.clips = [marked, clip(["3"])]
    project.split([marked.id])
    #expect(project.clips.map(\.part) == [part, nil])
    project.join(Set(project.clips.map(\.id)))
    #expect(project.clips.map(\.part) == [part])
    project.split([marked.id])
    #expect(project.clips.map(\.part) == [nil, nil])
  }

  /// `noFileIsEverLost()` fails if any combination of files makes one disappear or appear twice, or
  /// if it changes the order of what was there before.
  ///
  /// Some of these random links go in a circle, or from two files to the same one, as they could
  /// with damaged files.
  @Test func noFileIsEverLost() {
    var generator = SeededGenerator(seed: 46)
    for _ in 0..<1000 {
      var numbers = (0..<12).map(String.init).shuffled(using: &generator)
      var old: [ProjectClip] = []
      while numbers.count > 5 {
        let count = Int.random(in: 1...3, using: &generator)
        old.append(clip(Array(numbers.suffix(count))))
        numbers.removeLast(count)
      }
      let all = numbers + names(old).flatMap(\.self)
      let links = all.shuffled(using: &generator).prefix(8).map { first in
        (first, all[Int.random(in: 0..<all.count, using: &generator)])
      }
      let clips = add(numbers, to: old, with: links)
      let files = names(clips)
      #expect(files.flatMap(\.self).sorted() == all.sorted() && !files.contains([]))
      for clip in names(old) {
        #expect(files.contains { $0.joined(separator: " ").contains(clip.joined(separator: " ")) })
      }
      let kept = clips.map(\.id).filter(old.map(\.id).contains)
      #expect(kept == old.map(\.id).filter(kept.contains))
      #expect(clips.prefix(kept.count).map(\.id) == kept)
    }
  }
}
