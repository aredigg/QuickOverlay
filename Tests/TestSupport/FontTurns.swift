// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
public import Testing

/// `FontTurns` lets only a few tests use fonts at the same time.
///
/// ## Purpose
///
/// Core Text asks a service of macOS for fonts, and its answer needs one of the threads that Swift
/// has for tasks. If tests use fonts on all of these threads at once, the answer never comes, and
/// they wait forever. On a Mac with ten cores this happens with ten tests, and never with nine.
public struct FontTurns: SuiteTrait, TestTrait, TestScoping {
  /// `Line` is where tests wait for their turn.
  ///
  /// ## Purpose
  ///
  /// A test that waits here does not keep its thread.
  private actor Line {
    /// `free` is how many tests can begin at once.
    ///
    /// `Int`. At first half as many as there are cores, which leaves enough threads to macOS.
    private var free = max(1, ProcessInfo.processInfo.activeProcessorCount / 2)

    /// `waiting` are the tests that come next.
    ///
    /// `[CheckedContinuation<Void, Never>]`. In the order in which they came.
    private var waiting: [CheckedContinuation<Void, Never>] = []

    /// `init()` begins with an empty line.
    init() {}

    /// `deinit` has nothing to do, because the line stays as long as the tests run.
    deinit {}

    /// `enter()` returns when the test has its turn.
    func enter() async {
      guard free == 0 else {
        free -= 1
        return
      }
      await withCheckedContinuation { waiting.append($0) }
    }

    /// `leave()` gives the turn to the next test.
    func leave() {
      guard !waiting.isEmpty else {
        free += 1
        return
      }
      waiting.removeFirst().resume()
    }
  }

  /// `line` is the same for all tests of a process.
  ///
  /// `Line`. Empty at first.
  private static let line = Line()

  /// `isRecursive` tells if the tests inside of a suite get the trait too.
  ///
  /// `Bool`. Always `true`.
  public var isRecursive: Bool { true }

  /// `scopeProvider(for:testCase:)` decides what has to wait.
  ///
  /// - Parameters:
  ///   - test: `Test`. A suite or a test.
  ///   - testCase: `Test.Case?`. One run of a test. `nil` for suites, and for a test as a whole.
  /// - Returns: `FontTurns?`. `nil` for everything that contains other runs, because these could
  ///   otherwise never begin.
  public func scopeProvider(for test: Test, testCase: Test.Case?) -> FontTurns? {
    testCase == nil ? nil : self
  }

  /// `provideScope(for:testCase:performing:)` runs a test when it has its turn.
  ///
  /// - Parameters:
  ///   - test: `Test`. The test.
  ///   - testCase: `Test.Case?`. One run of it.
  ///   - function: `() async throws -> Void`. What the test does.
  /// - Throws: `any Error`. What the test throws.
  @concurrent public func provideScope(
    for test: Test, testCase: Test.Case?,
    performing function: @concurrent @Sendable () async throws -> Void
  ) async throws {
    await Self.line.enter()
    do {
      try await function()
    } catch {
      await Self.line.leave()
      throw error
    }
    await Self.line.leave()
  }
}

extension Trait where Self == FontTurns {
  /// `usesFonts` is for tests and suites that arrange or draw text.
  ///
  /// `FontTurns`. Only a few of them run at the same time.
  public static var usesFonts: FontTurns { FontTurns() }
}
