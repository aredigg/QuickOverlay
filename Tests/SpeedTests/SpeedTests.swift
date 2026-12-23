// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

/// `SpeedTests` holds everything that must be fast.
///
/// The tests run one after the other, because they would slow each other down. They are skipped in
/// ordinary test runs, where the code is not optimized and always slow.
@Suite(.serialized, .optimizedOnly) enum SpeedTests {}

extension Trait where Self == ConditionTrait {
  /// `optimizedOnly` skips tests if the code is not optimized.
  ///
  /// `Self`. A condition that also tells how to run the tests.
  fileprivate static var optimizedOnly: Self {
    #if DEBUG
      .disabled("Run them with `swift test -c release --filter SpeedTests`.")
    #else
      .enabled(if: true)
    #endif
  }
}
