// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import TestSupport

/// `WrittenFilms` are the files of a recording that a test plays.
///
/// ## Purpose
///
/// They are deleted at the end of the test. Only some tests can have films at the same time.
struct WrittenFilms: ~Copyable {
  /// `places` tells where the files are.
  ///
  /// `[URL]`. In the right order. They can be opened more than once.
  let places: [URL]

  /// `folder` holds the files.
  ///
  /// `TemporaryFolder`. It is deleted together with this.
  private let folder: TemporaryFolder

  /// `projector` lets the test play them.
  ///
  /// `Projector`. The next test gets it after this one.
  private let projector: Projector

  /// `init(_:)` writes the files, as soon as they can be played.
  ///
  /// - Parameter films: `[NumberedFilm]`. The files of the recording, in the right order.
  /// - Throws: `any Error`. If this Mac cannot write a film.
  init(_ films: [NumberedFilm]) async throws {
    let projector = await Projector()
    let folder = try TemporaryFolder()
    var places: [URL] = []
    for (number, film) in films.enumerated() {
      let place = folder.place.appending(path: "\(number).mov")
      try await film.write(to: place)
      places.append(place)
    }
    self.places = places
    self.folder = folder
    self.projector = projector
  }
}
