// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// `FilmStore` makes each film only once.
///
/// ## Purpose
///
/// Most tests need the same films. For macOS, it is much more work to compress a film than to play
/// it.
actor FilmStore {
  /// `shared` is used by all tests.
  ///
  /// `FilmStore`. It keeps the films until the last test has finished.
  static let shared = FilmStore()

  /// `films` holds everything that was asked for.
  ///
  /// `[NumberedFilm: Task<Data, any Error>]`. The content of each file, as soon as it is ready.
  private var films: [NumberedFilm: Task<Data, any Error>] = [:]

  /// `content(of:)` returns the file of a film.
  ///
  /// - Parameter film: `NumberedFilm`. The film.
  /// - Returns: `Data`. The content of a MOV file.
  /// - Throws: `any Error`. If this Mac cannot make it.
  func content(of film: NumberedFilm) async throws -> Data {
    let work = films[film] ?? Task { try await film.content() }
    films[film] = work
    return try await work.value
  }
}
