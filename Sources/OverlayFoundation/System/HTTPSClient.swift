// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `HTTPSClient` fetches content from the internet through encrypted connections.
///
/// ## Purpose
///
/// The client that the app uses. A server learns the address and the name of the program. It does
/// not learn the language of the Mac, which is otherwise a part of every request. Cookies,
/// passwords and copies are not kept, so a server cannot recognize the user the next time.
public struct HTTPSClient: WebClient {
  /// `program` is how the app introduces itself.
  ///
  /// `String`. Name and version. Map servers require it.
  private let program: String

  /// `session` makes the connections.
  ///
  /// `URLSession`. Remembers nothing.
  private let session: URLSession

  /// `init(program:)` prepares a client, without connecting to anything.
  ///
  /// - Parameter program: `String`. Name and version of the app, such as `QuickOverlay/1.0`.
  public init(program: String) {
    self.init(program: program, configuration: .ephemeral)
  }

  /// `init(program:configuration:)` prepares a client with given settings.
  ///
  /// - Parameters:
  ///   - program: `String`. Name and version of the app, such as `QuickOverlay/1.0`.
  ///   - configuration: `URLSessionConfiguration`. How to connect. Everything that could be
  ///     remembered about the user is switched off.
  init(program: String, configuration: URLSessionConfiguration) {
    configuration.httpCookieStorage = nil
    configuration.urlCredentialStorage = nil
    configuration.urlCache = nil
    self.program = program
    session = URLSession(configuration: configuration)
  }

  /// `fetch(_:)` asks a server for the content of one address, and waits for all of it.
  ///
  /// - Parameter address: `URL`. What to fetch. Must start with `https`.
  /// - Returns: `Data`. The content. Empty if the server has nothing for this address.
  /// - Throws: `WebError`. `insecure` if the address does not start with `https`. Then nothing is
  ///   sent.
  public func fetch(_ address: URL) async throws(WebError) -> Data {
    guard address.scheme?.lowercased() == "https" else { throw .insecure }
    var request = URLRequest(url: address)
    request.setValue(program, forHTTPHeaderField: "User-Agent")
    request.setValue("*", forHTTPHeaderField: "Accept-Language")
    let answer: (content: Data, response: URLResponse)
    do {
      answer = try await session.data(for: request)
    } catch {
      throw WebError(error)
    }
    let status = (answer.response as? HTTPURLResponse)?.statusCode ?? 0
    guard (200..<300).contains(status) else { throw .rejected(status: status) }
    return answer.content
  }
}
