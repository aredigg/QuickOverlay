// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing

@testable import OverlayFoundation

/// `HTTPSClientTests` guards what leaves the Mac, and that problems with a server are understood.
@Suite(.timeLimit(.minutes(1))) struct HTTPSClientTests {
  /// `client` is what every test looks at.
  ///
  /// `HTTPSClient`. All its requests go to ``StubServer``.
  private let client: HTTPSClient = {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [StubServer.self]
    return HTTPSClient(program: "QuickOverlay/0.1", configuration: configuration)
  }()

  /// `contentArrives(_:)` fails if content is changed, or if the server is not told the name of the
  /// program, which map servers require.
  ///
  /// - Parameter scheme: `String`. The start of the address. Users may write it in capitals.
  /// - Throws: `WebError`, or an error from the test library if the address is not valid.
  @Test(arguments: ["https", "HTTPS"])
  func contentArrives(_ scheme: String) async throws {
    let content = Data([0, 13, 10, 255, 0])
    let server = try StubServer.address(answering: .content(bytes: content, status: 200))
    let address = try replaceScheme(of: server, with: scheme)
    #expect(try await client.fetch(address) == content)
    let requests = StubServer.requests(to: address)
    #expect(requests.map(\.url) == [address])
    #expect(requests.map(\.httpMethod) == ["GET"])
    #expect(requests.map { $0.value(forHTTPHeaderField: "User-Agent") } == ["QuickOverlay/0.1"])
  }

  /// `languageStaysPrivate()` fails if a server learns the language of the user, which the Mac adds
  /// to every request unless it is replaced.
  @Test func languageStaysPrivate() async throws {
    let address = try StubServer.address(answering: .content(bytes: Data(), status: 200))
    _ = try await client.fetch(address)
    let requests = StubServer.requests(to: address)
    #expect(requests.map { $0.value(forHTTPHeaderField: "Accept-Language") } == ["*"])
  }

  /// `nothingIsKept()` fails if a server can recognize the user again, because cookies, passwords
  /// or copies are kept from one request to the next.
  ///
  /// ``StubServer`` stands above the part of the Mac that handles them, so the settings are
  /// checked.
  @Test func nothingIsKept() {
    let configuration = URLSessionConfiguration.default
    _ = HTTPSClient(program: "QuickOverlay/0.1", configuration: configuration)
    #expect(configuration.httpCookieStorage == nil)
    #expect(configuration.urlCredentialStorage == nil)
    #expect(configuration.urlCache == nil)
  }

  /// `refusalsAreNotContent(_:)` fails if the error page of a server is taken for a map.
  ///
  /// - Parameter status: `Int`. A result that means that the content was not delivered.
  /// - Throws: An error from the test library if the address is not valid.
  @Test(arguments: [199, 300, 304, 404, 429, 500])
  func refusalsAreNotContent(_ status: Int) async throws {
    let page = Data("Sorry".utf8)
    let address = try StubServer.address(answering: .content(bytes: page, status: status))
    await #expect(throws: WebError.rejected(status: status)) { try await client.fetch(address) }
  }

  /// `emptyAnswersAreContent()` fails if a tile without anything on it is taken for a fault.
  @Test func emptyAnswersAreContent() async throws {
    let address = try StubServer.address(answering: .content(bytes: Data(), status: 204))
    #expect(try await client.fetch(address).isEmpty)
  }

  /// `problemsAreTold(_:as:)` fails if the user would be given the wrong reason.
  ///
  /// - Parameters:
  ///   - code: `URLError.Code`. The reason that the Mac gives.
  ///   - error: `WebError`. The reason that the app must give.
  /// - Throws: An error from the test library if the address is not valid.
  @Test(arguments: [
    (URLError.Code.notConnectedToInternet, WebError.offline),
    (.dataNotAllowed, .offline),
    (.internationalRoamingOff, .offline),
    (.timedOut, .unreachable),
    (.cannotFindHost, .unreachable),
    (.cannotConnectToHost, .unreachable),
    (.dnsLookupFailed, .unreachable),
    (.networkConnectionLost, .unreachable),
    (.secureConnectionFailed, .insecure),
    (.serverCertificateHasBadDate, .insecure),
    (.serverCertificateUntrusted, .insecure),
    (.serverCertificateHasUnknownRoot, .insecure),
    (.serverCertificateNotYetValid, .insecure),
    (.appTransportSecurityRequiresSecureConnection, .insecure),
    (.cancelled, .cancelled),
    (.cannotDecodeContentData, .failed(.cannotDecodeContentData)),
  ])
  func problemsAreTold(_ code: URLError.Code, as error: WebError) async throws {
    let address = try StubServer.address(answering: .failure(code))
    await #expect(throws: error) { try await client.fetch(address) }
  }

  /// `onlyEncryptedAddressesAreUsed(_:)` fails if others on the way can see which places the user
  /// looks at, or if a server can make the app read a file on the Mac.
  ///
  /// - Parameter scheme: `String`. The start of an address that must not be used.
  /// - Throws: An error from the test library if the address is not valid.
  @Test(arguments: ["http", "file", "ftp", "data"])
  func onlyEncryptedAddressesAreUsed(_ scheme: String) async throws {
    let server = try StubServer.address(answering: .content(bytes: Data(), status: 200))
    let address = try replaceScheme(of: server, with: scheme)
    await #expect(throws: WebError.insecure) { try await client.fetch(address) }
    #expect(StubServer.requests(to: address).isEmpty)
  }

  /// `cancelledRequestsEnd()` fails if a request goes on, or is shown as a fault, after the user
  /// has closed the map.
  @Test func cancelledRequestsEnd() async throws {
    let address = try StubServer.address(answering: .silence)
    let request = Task { try await client.fetch(address) }
    request.cancel()
    await #expect(throws: WebError.cancelled) { try await request.value }
  }

  /// `replaceScheme(of:with:)` changes the start of an address.
  ///
  /// - Parameters:
  ///   - address: `URL`. The address to change.
  ///   - scheme: `String`. The new start, without the colon.
  /// - Returns: `URL`. The same server and path.
  /// - Throws: An error from the test library if the result is not an address.
  private func replaceScheme(of address: URL, with scheme: String) throws -> URL {
    var parts = try #require(URLComponents(url: address, resolvingAgainstBaseURL: false))
    parts.scheme = scheme
    return try #require(parts.url)
  }
}
