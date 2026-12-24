// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import ProjectChecks

/// `DocumentationRuleTests` guards that every declaration can be judged from its documentation.
@Suite struct DocumentationRuleTests {
  /// `completeDocumentationPasses()` fails if documentation in our format is reported.
  @Test func completeDocumentationPasses() {
    let code = """
      /// `Dial` shows a value.
      ///
      /// ## Purpose
      ///
      /// Makes a speed readable.
      @MainActor public struct Dial<Value> {
        /// `limit` is the highest value.
        ///
        /// `Double`. In meters per second.
        let limit: Double

        /// `names` holds words.
        ///
        /// `Dictionary<String,
        /// Int>`. May be empty.
        private var names: Dictionary<String, Int> = [:]

        /// `level` is guessed by the compiler.
        ///
        /// `Int`. Zero or more.
        private var level = 0

        /// `Kind` is a sort of dial.
        ///
        /// ## Purpose
        ///
        /// Decides the look.
        enum Kind {
          /// `plain` has no marks.
          case plain

          /// `marked(count:color:)` has marks.
          ///
          /// - Parameters:
          ///   - count: `Int`. How many marks.
          ///   - color: `String`. The name of a color.
          case marked(count: Int, color: String)

          /// `sized(_:)` has a size.
          ///
          /// `Double`. In points.
          case sized(Double)
        }

        /// `init(limit:work:)` creates a dial.
        ///
        /// - Parameters:
        ///   - limit: `Double`. The highest value, which can be described
        ///     over more than one line.
        ///   - work: `(Int) async -> Void`. Runs later.
        init(limit: Double, work: @escaping @Sendable (Int) async -> Void) { }

        /// `read(from:)` reads a value.
        ///
        /// - Parameter place: `Int`. Where to read.
        /// - Returns: `Double?`. The value, or `nil` if nothing
        ///   stands there.
        /// - Throws: `ReadError` if the file is damaged
        ///   or missing.
        func read(from place: Int) throws(ReadError) -> Double? { nil }

        /// `==(_:_:)` compares two dials.
        ///
        /// - Parameters:
        ///   - left: `Dial`. The first.
        ///   - right: `Dial`. The second.
        /// - Returns: `Bool`. `true` if they are equal.
        static func == (left: Dial, right: Dial) -> Bool { true }
      }

      extension Dial {
        /// `Handler` is work to do.
        typealias Handler = () -> Void
      }

      /// `DialTests` guards the dial.
      @Suite struct DialTests {
        /// `limitIsKept()` fails if a dial forgets its limit.
        @Test func limitIsKept() async throws { }
      }
      """
    let project = Project(files: [ProjectFile(path: "Sources/A/A.swift", text: code)])
    #expect(DocumentationRule().findings(in: project).map(\.description) == [])
  }

  /// `metalCodeFollowsTheSameRules()` fails if Metal code needs less documentation than Swift, or
  /// if correct documentation is refused there.
  @Test func metalCodeFollowsTheSameRules() {
    let code = """
      #include <metal_stdlib>
      using namespace metal;

      /// `Corner` is one corner of a shape.
      ///
      /// ## Purpose
      ///
      /// Carries values to each pixel.
      struct Corner {
        /// `position` is where it is.
        ///
        /// `float4`. In pixels.
        float4 position [[position]];
      };

      /// `limit` is the highest value.
      ///
      /// `float`. In pixels.
      constant float limit = 2.0;

      /// `paint(_:_:)` colors one pixel.
      ///
      /// - Parameters:
      ///   - corner: `Corner`. Where it is.
      ///   - colors: `constant float4 *`. All colors.
      /// - Returns: `half4`. The color.
      fragment half4 paint(Corner corner [[stage_in]], constant float4 *colors [[buffer(0)]]) {
        return half4(colors[int(limit)]);
      }
      """
    let path = "Sources/A/A.metal"
    #expect(DocumentationRule().lines(in: code, at: path) == [])
    let faults = [
      ("///   - colors: `constant float4 *`.", "///   - colors: `float4`."),
      ("/// - Returns: `half4`. The color.\n", ""),
      ("///   - corner: `Corner`. Where it is.\n", ""),
      ("  /// `float4`. In pixels.", "  /// In pixels."), ("/// ## Purpose", "///"),
      ("/// `limit` is", "/// This is"),
    ]
    for (text, fault) in faults {
      let changed = code.replacing(text, with: fault)
      #expect(DocumentationRule().lines(in: changed, at: path).count == 1, "\(text)")
    }
  }

  /// `Fault` is a piece of code with one fault in its documentation.
  ///
  /// ## Purpose
  ///
  /// Shows in the test report which fault was not found.
  struct Fault: Sendable, CustomTestStringConvertible {
    /// `testDescription` names the fault in the test report.
    ///
    /// `String`. A few words.
    let testDescription: String

    /// `code` is Swift code with the fault.
    ///
    /// `String`. Everything else in it is correct.
    let code: String

    /// `init(_:_:)` creates a fault.
    ///
    /// - Parameters:
    ///   - name: `String`. What is wrong.
    ///   - code: `String`. Swift code with exactly that fault.
    init(_ name: String, _ code: String) {
      testDescription = name
      self.code = code
    }
  }

  /// `faults` holds one example of each fault that must be found.
  ///
  /// `[Fault]`. Each gives exactly one finding.
  static let faults = [
    Fault("no documentation on a private property", "private let size: Int = 1"),
    Fault("no documentation on a member of an extension", "extension Array { func go() { } }"),
    Fault("empty line in between", "/// `Way` is a way.\n\ntypealias Way = Int"),
    Fault("name missing", "/// Runs the engine.\nfunc run() { }"),
    Fault(
      "name without labels",
      "/// `run` runs it.\n///\n/// - Parameter a: `Int`. It.\nfunc run(a: Int) { }"),
    Fault("nothing but the name", "/// `run()`\nfunc run() { }"),
    Fault("note about later work", "/// `run()` runs. TODO: faster.\nfunc run() { }"),
    Fault("type without a purpose", "/// `Dial` shows a value.\nstruct Dial { }"),
    Fault(
      "purpose without text", "/// `Dial` shows a value.\n///\n/// ## Purpose\nstruct Dial { }"),
    Fault(
      "another section in place of the purpose",
      "/// `Dial` shows a value.\n///\n/// ## Look\n///\n/// It is round.\nstruct Dial { }"),
    Fault("parameter missing", "/// `go(_:)` goes.\nfunc go(_ far: Int) { }"),
    Fault(
      "second parameter missing",
      "/// `go(a:b:)` goes.\n///\n/// - Parameters:\n///   - a: `Int`. One.\nfunc go(a: Int, b: Int) { }"
    ),
    Fault(
      "parameter without a type",
      "/// `go(a:)` goes.\n///\n/// - Parameter a: Far.\nfunc go(a: Int) { }"),
    Fault(
      "parameter with an old type",
      "/// `go(a:)` goes.\n///\n/// - Parameter a: `Int`. Far.\nfunc go(a: Double) { }"),
    Fault("parameter without a name", "/// `go(_:)` goes.\nfunc go(_: Int) { }"),
    Fault("result missing", "/// `go()` goes.\nfunc go() -> Int { 1 }"),
    Fault(
      "result with an old type",
      "/// `go()` goes.\n///\n/// - Returns: `Int`. Far.\nfunc go() -> Int? { 1 }"),
    Fault("error missing", "/// `go()` goes.\nfunc go() throws { }"),
    Fault(
      "error with an old type",
      "/// `go()` goes.\n///\n/// - Throws: `OldError` always.\nfunc go() throws(NewError) { }"),
    Fault("property without a type", "/// `size` is a size.\nlet size: Int = 1"),
    Fault(
      "property with an old type", "/// `size` is a size.\n///\n/// `Int`. Big.\nlet size: Int? = 1"
    ),
    Fault("guessed property without a type", "/// `size` is a size.\nlet size = 1"),
    Fault(
      "guessed property with another word in place of the type",
      "/// `size` is a size.\n///\n/// `nil` means that it is unknown.\nlet size = other"),
    Fault(
      "guessed property that mentions something else",
      "/// `size` is a size.\n///\n/// Used by `other`.\nlet size = 1"),
    Fault(
      "second case on a line",
      "/// `Way` is a way.\n///\n/// ## Purpose\n///\n/// Shows it.\nenum Way {\n  /// `up` is up.\n  case up, down\n}"
    ),
    Fault(
      "value in a case",
      "/// `Way` is a way.\n///\n/// ## Purpose\n///\n/// Shows it.\nenum Way {\n  /// `up(far:)` is up.\n  case up(far: Int)\n}"
    ),
    Fault(
      "value without a name in a case",
      "/// `Way` is a way.\n///\n/// ## Purpose\n///\n/// Shows it.\nenum Way {\n  /// `up(_:)` is up.\n  case up(Int)\n}"
    ),
    Fault("code that is not understood", "print(1)"),
  ]

  /// `everyFaultIsFound(_:)` fails if incomplete documentation passes.
  ///
  /// - Parameter fault: `Fault`. Code with one fault.
  @Test(arguments: faults)
  func everyFaultIsFound(_ fault: Fault) {
    let project = Project(files: [ProjectFile(path: "Sources/A/A.swift", text: fault.code)])
    #expect(DocumentationRule().findings(in: project).count == 1)
  }
}
