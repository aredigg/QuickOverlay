// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `TestMacroRule` keeps `#expect` and `#require` out of closures.
///
/// ## Purpose
///
/// Swift 6.4 gives each closure a number. In a macro that stands inside a closure, it starts to
/// count again. If two closures then have the same number and the same type, one of them runs the
/// code of the other. There is no message, and a test can pass although it should fail. In a
/// function, also in a nested one, the numbers are right.
struct TestMacroRule: ProjectRule {
  /// `Scope` is what a pair of brackets surrounds.
  ///
  /// ## Purpose
  ///
  /// Only closures confuse the compiler.
  private enum Scope {
    /// `closure` is code that is handed over like a value.
    case closure

    /// `function` is the body of a function or of a computed property.
    case function

    /// `part` belongs to the code around it, such as a loop, a condition or a list.
    case part
  }

  /// `Level` is a place inside some brackets.
  ///
  /// ## Purpose
  ///
  /// The words before a brace tell what it opens.
  private struct Level {
    /// `scope` is what the innermost brackets surround.
    ///
    /// `Scope`. The file itself counts as a function.
    let scope: Scope

    /// `hasStatements` tells if there are braces around this place.
    ///
    /// `Bool`. `false` in a list of values, where a word such as `for` is only a label.
    let hasStatements: Bool

    /// `next` is what the next brace opens.
    ///
    /// `Scope`. A closure, unless a keyword stands before it.
    var next = Scope.closure
  }

  /// `macros` holds the names of the macros that check something.
  ///
  /// `Set<String>`. Written with their number sign.
  private static let macros: Set<String> = ["#expect", "#require"]

  /// `keywords` tells what the braces after a keyword surround.
  ///
  /// `[String: Scope]`. Braces after anything else belong to a closure.
  private static let keywords: [String: Scope] = [
    "catch": .part, "defer": .part, "deinit": .function, "didSet": .function, "do": .part,
    "else": .part, "for": .part, "func": .function, "get": .function, "if": .part,
    "init": .function, "repeat": .part, "set": .function, "subscript": .function,
    "switch": .part, "var": .function, "while": .part, "willSet": .function,
  ]

  /// `findings(in:)` looks for macros that stand inside a closure.
  ///
  /// - Parameter project: `Project`. Everything that is checked.
  /// - Returns: `[Finding]`. One for each macro, in the order of the files.
  func findings(in project: Project) -> [Finding] {
    project.files.flatMap { file in
      positions(in: file.source?.code ?? []).map {
        Finding(
          path: file.path, position: $0,
          message: "Swift 6.4 can run the wrong code here. Move this out of the closure.")
      }
    }
  }

  /// `positions(in:)` finds the macros inside closures.
  ///
  /// - Parameter code: `[Token]`. The whole file without comments.
  /// - Returns: `[SourcePosition]`. Where each of them starts.
  private func positions(in code: [Token]) -> [SourcePosition] {
    var found: [SourcePosition] = []
    var levels = [Level(scope: .function, hasStatements: true)]
    for (index, token) in code.enumerated() {
      let last = levels.count - 1
      if startsStatement(at: index, in: code) { levels[last].next = .closure }
      switch token.kind {
      case .directive where Self.macros.contains(token.text):
        let around = levels.last { $0.scope != .part }
        if around?.scope == .closure { found.append(token.position) }
      case .word where levels[last].hasStatements && (index == 0 || code[index - 1].text != "."):
        levels[last].next = Self.keywords[token.text] ?? levels[last].next
      case .symbol:
        follow(token.text, through: &levels)
      default:
        break
      }
    }
    return found
  }

  /// `startsStatement(at:in:)` tells if a line does not continue the one above.
  ///
  /// - Parameters:
  ///   - index: `Int`. A place in the code.
  ///   - code: `[Token]`. The whole file without comments.
  /// - Returns: `Bool`. `false` inside a line, after a comma or an operator, and in front of a word
  ///   that belongs to what stands above.
  private func startsStatement(at index: Int, in code: [Token]) -> Bool {
    guard index > 0, code[index].isFirstOnLine, code[index].text != "where" else { return false }
    let isOperator = code[index].kind == .symbol && !["(", "["].contains(code[index].text)
    let previous = code[index - 1]
    return !isOperator && (previous.kind != .symbol || [")", "]", "}"].contains(previous.text))
  }

  /// `follow(_:through:)` notices when brackets open or close.
  ///
  /// A property with a value has no body, so a brace after it opens a closure.
  ///
  /// - Parameters:
  ///   - symbol: `String`. An operator or a punctuation mark.
  ///   - levels: `inout [Level]`. All open brackets, with the innermost ones at the end.
  private func follow(_ symbol: String, through levels: inout [Level]) {
    let last = levels.count - 1
    switch symbol.last {
    case "{":
      levels.append(Level(scope: levels[last].next, hasStatements: true))
    case "(", "[":
      levels.append(Level(scope: .part, hasStatements: false))
    case ")", "]", "}":
      if last > 0 { levels.removeLast() }
    case "=" where symbol == "=" && levels[last].next == .function:
      levels[last].next = .closure
    default:
      break
    }
  }
}
