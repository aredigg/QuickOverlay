// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import ProjectChecks

/// `SwiftParserTests` guards that no declaration is missed or misread.
@Suite struct SwiftParserTests {
  /// `outline(of:)` lists the declarations in a piece of code.
  ///
  /// - Parameter code: `String`. The Swift code to read.
  /// - Returns: `String`. One line for each declaration, moved in for each level.
  private func outline(of code: String) -> String {
    let file = SwiftParser.file(from: code)
    return lines(for: file.declarations, indent: "").joined(separator: "\n")
  }

  /// `lines(for:indent:)` describes declarations and their members.
  ///
  /// - Parameters:
  ///   - declarations: `[Declaration]`. What to describe.
  ///   - indent: `String`. What to put in front of each line.
  /// - Returns: `[String]`. One line for each declaration.
  private func lines(for declarations: [Declaration], indent: String) -> [String] {
    declarations.flatMap { declaration in
      var line = "\(indent)\(declaration.kind) \(declaration.fullName)"
      for parameter in declaration.parameters {
        line += " | \(parameter.name ?? "-"): \(parameter.type)"
      }
      if let thrown = declaration.thrownType { line += " throws \(thrown)" }
      if let type = declaration.type { line += " -> \(type)" }
      if !declaration.inheritedTypes.isEmpty {
        line += " : " + declaration.inheritedTypes.joined(separator: ", ")
      }
      return [line] + lines(for: declaration.members, indent: indent + "  ")
    }
  }

  /// `everyKindIsFound()` fails if one sort of declaration is never checked.
  @Test func everyKindIsFound() {
    let code = """
      public final class Player: NSObject, @unchecked Sendable {
        private(set) lazy var rate: Double = 1
        class func make() -> Player { Player() }
        static let shared = Player(), other = 2
        subscript(index: Int) -> Int { index }
        subscript(at place: Int) -> Int { get { place } set { } }
        deinit { stop() }
        nonisolated(unsafe) var raw: Int
      }
      @MainActor actor Store<Key, Value> where Key: Hashable { }
      @Suite("Name", .serialized) struct Point { }
      indirect enum Shape: Equatable { case empty }
      protocol Reader { associatedtype Output: Sendable; func read() -> Output }
      typealias Handler = @Sendable (Int) -> Void
      extension Array<Int>.Index: Reader where Element == Int { func end() { } }
      """
    #expect(
      outline(of: code) == """
        class Player : NSObject, Sendable
          property rate -> Double
          function make() -> Player
          property shared
          property other
          subscript subscript(_:) | index: Int -> Int
          subscript subscript(at:) | place: Int -> Int
          deinitializer deinit
          property raw -> Int
        actor Store
        structure Point
        enumeration Shape : Equatable
          enumerationCase empty
        protocol Reader
          associatedType Output : Sendable
          function read() -> Output
        typeAlias Handler -> (Int) -> Void
        extension Array<Int>.Index : Reader
          function end()
        """)
  }

  /// `signaturesAreExact()` fails if a parameter or a type is cut off or invented.
  @Test func signaturesAreExact() {
    let code = """
      func plain() { }
      func pick<T: Comparable>(_ a: T, from list: [String: Set<T>], or other: T? = nil) -> T? { nil }
      func run(_ work: @escaping @Sendable (Int, String) async throws -> Void = { _, _ in }) { }
      func fill(_ buffer: inout [UInt8], with values: UInt8..., size: Int = max(1, 2)) { }
      func table(rows: Dictionary<String, Int> = Dictionary<String, Int>(), wide: Bool = 1 < 2) { }
      func load(at place: Int) async throws(ReadError) -> some Collection<Int> { [] }
      func each() throws -> [Int]
      func split(
        text: String,
        at mark: Character
      ) -> (
        String, String
      ) { ("", "") }
      static func == (left: Self, right: Self) -> Bool { true }
      init?(rawValue: Int) { nil }
      init?<S: Sequence>(exactly values: S) { nil }
      convenience init<S>(_ values: S) throws where S: Sequence<Int> { }
      """
    #expect(
      outline(of: code) == """
        function plain()
        function pick(_:from:or:) | a: T | list: [String: Set<T>] | other: T? -> T?
        function run(_:) | work: (Int, String) async throws -> Void
        function fill(_:with:size:) | buffer: inout [UInt8] | values: UInt8... | size: Int
        function table(rows:wide:) | rows: Dictionary<String, Int> | wide: Bool
        function load(at:) | place: Int throws ReadError -> some Collection<Int>
        function each() throws any Error -> [Int]
        function split(text:at:) | text: String | mark: Character -> ( String, String )
        function ==(_:_:) | left: Self | right: Self -> Bool
        initializer init(rawValue:) | rawValue: Int
        initializer init(exactly:) | values: S
        initializer init(_:) | values: S throws any Error
        """)
  }

  /// `namesCanStateTheirModule()` fails if two colons between a module and a name end a type.
  @Test func namesCanStateTheirModule() {
    let code = """
      extension Swift::Array: Swift::Sendable where Element: Swift::Sendable {
        @_Concurrency.MainActor var first: Foundation::Data { Foundation::Data() }
        @SwiftUI::State<Int>(wrapped: 1) private var second = 2
        func read(from place: Swift::Int = 1) -> Foundation::Data.Index { 0 }
      }
      """
    #expect(
      outline(of: code) == """
        extension Swift::Array : Swift::Sendable
          property first -> Foundation::Data
          property second
          function read(from:) | place: Swift::Int -> Foundation::Data.Index
        """)
  }

  /// `listsCanBeExtended()` fails if members in an extension of a list or a dictionary are not
  /// checked, because its type starts with a bracket.
  @Test func listsCanBeExtended() {
    let code = """
      extension [UInt8] { static func box() -> [UInt8] { [] } }
      extension [String: Int]: Reader { var total: Int { 0 } }
      """
    #expect(
      outline(of: code) == """
        extension [UInt8]
          function box() -> [UInt8]
        extension [String: Int] : Reader
          property total -> Int
        """)
  }

  /// `propertiesEndWhereTheyShould()` fails if a long value hides the next declaration.
  @Test func propertiesEndWhereTheyShould() {
    let code = """
      let sum =
        first
        + second
      let names = ["a", "b"]
        .map { $0.uppercased() }
        .filter { name in name != "}" }
      var size: CGSize { CGSize(width: 1, height: 2) }
      var level = 3 { didSet { update() } }
      let table: [String: Int] = Dictionary<String, Int>()
      let grade = if level > 2 { "high" } else { "low" }
      let kind = switch level { case 1: "a" default: "b" }
      @State private var isOn = false
      let package = Package(name: "x")
      package func reset() { }
      let (left, right) = halves()
      let action: () -> Void = { print("done") }
      let last = 1
      """
    #expect(
      outline(of: code) == """
        property sum
        property names
        property size -> CGSize
        property level
        property table -> [String: Int]
        property grade
        property kind
        property isOn
        property package
        function reset()
        property left
        property right
        property action -> () -> Void
        property last
        """)
  }

  /// `casesKeepTheirValues()` fails if values in cases are lost or taken for new cases.
  @Test func casesKeepTheirValues() {
    let code = """
      enum Message: Int {
        case start, stop
        case move(Double, to: Point, _ smooth: Bool = true)
        case failed(any Error)
        case table([String: Int])
        case first = 1, second = 2
        case done
      }
      """
    #expect(
      outline(of: code) == """
        enumeration Message : Int
          enumerationCase start
          enumerationCase stop
          enumerationCase move(_:to:_:) | -: Double | to: Point | smooth: Bool
          enumerationCase failed(_:) | -: any Error
          enumerationCase table(_:) | -: [String: Int]
          enumerationCase first
          enumerationCase second
          enumerationCase done
        """)
  }

  /// `requirementsNeedNoBody()` fails if a protocol's requirements run into each other.
  @Test func requirementsNeedNoBody() {
    let code = """
      protocol Source: AnyObject {
        var name: String { get }
        static var all: [Self] { get async throws }
        func value<T>(at time: T) -> Double where T: BinaryInteger
        func stop()
        init(name: String)
        subscript(_ index: Int) -> Double { get }
      }
      """
    #expect(
      outline(of: code) == """
        protocol Source : AnyObject
          property name -> String
          property all -> [Self]
          function value(at:) | time: T -> Double
          function stop()
          initializer init(name:) | name: String
          subscript subscript(_:) | index: Int -> Double
        """)
  }

  /// `conditionalCodeIsRead()` fails if code for one system only escapes the checks.
  @Test func conditionalCodeIsRead() {
    let code = """
      #if os(macOS) && !DEBUG
        func mac() { }
      #elseif os(iOS)
        func phone() { }
      #else
        let other = 1
      #endif
      #Preview("Dial", traits: .fixedLayout(width: 10, height: 10)) {
        let inner = 1
      }
      func end() { }
      """
    #expect(
      outline(of: code) == """
        function mac()
        function phone()
        property other
        function end()
        """)
  }

  /// `localDeclarationsAreLeftOut()` fails if variables inside a method need documentation.
  @Test func localDeclarationsAreLeftOut() {
    let code = """
      func outer() {
        let local = 1
        func inner() { }
        struct Hidden { let x = 1 }
      }
      """
    #expect(outline(of: code) == "function outer()")
  }

  /// `documentationBelongsToWhatIsDirectlyBelow()` fails if documentation is lost or misplaced.
  @Test func documentationBelongsToWhatIsDirectlyBelow() {
    let code = """
      // notice

      /// Far away.

      /// First line.
      ///
      /// More.
      @MainActor
      public struct Dial {
        /// The size.
        let size = 1  /// behind
        // aside
        let angle = 2
        func draw() {
          /// inside
        }
        /// lonely
      }
      """
    let file = SwiftParser.file(from: code)
    let dial = file.declarations.first
    #expect(dial?.documentation == [" First line.", "", " More."])
    #expect(dial?.attributes == ["MainActor"])
    #expect(dial?.modifiers == ["public"])
    #expect(dial?.members.map(\.documentation) == [[" The size."], [], []])
    #expect(
      file.looseComments.map(\.text) == [
        "// notice", "/// Far away.", "/// behind", "// aside", "/// inside", "/// lonely",
      ])
  }

  /// `importsAreFound()` fails if a file can use a module without the checks noticing.
  @Test func importsAreFound() {
    let code = """
      import SwiftUI
      public import Foundation.NSURL
      @testable import Telemetry
      import struct Metal.MTLSize
      let a = 1
      """
    let file = SwiftParser.file(from: code)
    #expect(file.imports.map(\.module) == ["SwiftUI", "Foundation", "Telemetry", "Metal"])
    #expect(file.imports.last?.position == SourcePosition(line: 4, column: 15))
    #expect(file.declarations.map(\.name) == ["a"])
  }

  /// `unknownCodeIsReported()` fails if code that is not understood passes in silence.
  @Test func unknownCodeIsReported() {
    let file = SwiftParser.file(
      from: """
        let a = 1
        print("loose statement") { let hidden = 1 }
        infix operator <>: AdditionPrecedence
        func b() { }
        }
        func c() { }
        """)
    #expect(file.unknownCode.map(\.line) == [2, 3, 5])
    #expect(file.declarations.map(\.name) == ["a", "b", "c"])
  }

  /// `namesOfDeclarationsAreMarked()` fails if a declaration counts as its own use.
  @Test func namesOfDeclarationsAreMarked() {
    let code = "func move(to point: Point, by step: Int = size) { point } \n let size = 1"
    let file = SwiftParser.file(from: code)
    let uses = file.code.indices.filter {
      file.code[$0].kind == .word && !file.declaredNames.contains($0)
    }
    #expect(
      uses.map { file.code[$0].text } == ["func", "Point", "Int", "size", "point", "let"])
    #expect(file.declarations.map { file.code[$0.extent.lowerBound].text } == ["func", "let"])
    #expect(file.declarations.map { file.code[$0.extent.upperBound - 1].text } == ["}", "1"])
  }
}
