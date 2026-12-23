// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `WebClient` fetches content from the internet.
///
/// ## Purpose
///
/// The only way from the app to the internet. A request holds nothing but an address, so nothing
/// else can leave the Mac. Tests use a client of their own, and never depend on a server.
public protocol WebClient: Sendable {
  /// `fetch(_:)` asks a server for the content of one address, and waits for all of it.
  ///
  /// - Parameter address: `URL`. What to fetch.
  /// - Returns: `Data`. The content. Empty if the server has nothing for this address.
  /// - Throws: `WebError`. If the content did not arrive.
  func fetch(_ address: URL) async throws(WebError) -> Data
}
