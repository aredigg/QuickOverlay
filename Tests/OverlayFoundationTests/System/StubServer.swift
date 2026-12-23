// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Synchronization

/// `StubServer` answers requests inside the tests.
///
/// ## Purpose
///
/// Tests never use the internet. This class takes the place of the network, and remembers what was
/// sent. Each test uses its own host, so that tests can run at the same time.
final class StubServer: URLProtocol {
  /// `Answer` is what a server does with a request.
  ///
  /// ## Purpose
  ///
  /// Lets a test decide what goes wrong.
  enum Answer {
    /// `content(bytes:status:)` delivers something.
    ///
    /// - Parameters:
    ///   - bytes: `Data`. What is delivered.
    ///   - status: `Int`. The number that tells the result, for example 404.
    case content(bytes: Data, status: Int)

    /// `failure(_:)` breaks the connection.
    ///
    /// `URLError.Code`. The reason that the Mac gives.
    case failure(URLError.Code)

    /// `silence` never answers.
    case silence
  }

  /// `Host` is one server on the invented internet.
  ///
  /// ## Purpose
  ///
  /// Keeps the answer and the requests of one test together.
  private struct Host {
    /// `answer` is what every request gets.
    ///
    /// `Answer`. Decided when the test starts.
    let answer: Answer

    /// `requests` holds everything that was sent.
    ///
    /// `[URLRequest]`. The first request first.
    var requests: [URLRequest] = []
  }

  /// `hosts` holds all servers.
  ///
  /// `Mutex<[String: Host]>`. The key is the name of the host.
  private static let hosts = Mutex<[String: Host]>([:])

  /// `address(answering:)` opens a new server.
  ///
  /// - Parameter answer: `Answer`. What every request gets.
  /// - Returns: `URL`. An address on this server.
  /// - Throws: An error from the test library if the address is not valid.
  static func address(answering answer: Answer) throws -> URL {
    let name = "\(UUID().uuidString.lowercased()).example"
    hosts.withLock { $0[name] = Host(answer: answer) }
    return try URL("https://\(name)/tile", strategy: .url)
  }

  /// `requests(to:)` tells what was sent to a server.
  ///
  /// - Parameter address: `URL`. Any address on the server.
  /// - Returns: `[URLRequest]`. The first request first.
  static func requests(to address: URL) -> [URLRequest] {
    hosts.withLock { $0[address.host() ?? ""]?.requests ?? [] }
  }

  /// `canInit(with:)` takes every request, so that none reaches the internet.
  ///
  /// - Parameter request: `URLRequest`. Not looked at.
  /// - Returns: `Bool`. Always `true`.
  override class func canInit(with request: URLRequest) -> Bool {
    true
  }

  /// `canonicalRequest(for:)` keeps the request as it is.
  ///
  /// - Parameter request: `URLRequest`. What is about to be sent.
  /// - Returns: `URLRequest`. The same request.
  override class func canonicalRequest(for request: URLRequest) -> URLRequest {
    request
  }

  /// `startLoading()` remembers the request and answers it.
  override func startLoading() {
    guard let address = request.url, let name = address.host() else { return }
    let answer = Self.hosts.withLock {
      $0[name]?.requests.append(request)
      return $0[name]?.answer
    }
    switch answer {
    case .content(let bytes, let status):
      guard
        let response = HTTPURLResponse(
          url: address, statusCode: status, httpVersion: nil, headerFields: nil)
      else { return }
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .allowed)
      client?.urlProtocol(self, didLoad: bytes)
      client?.urlProtocolDidFinishLoading(self)
    case .failure(let code):
      client?.urlProtocol(self, didFailWithError: URLError(code))
    case .silence, nil:
      return
    }
  }

  /// `stopLoading()` has nothing to stop, because every answer is given at once.
  override func stopLoading() {}
}
