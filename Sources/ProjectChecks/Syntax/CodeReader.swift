// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `CodeReader` walks through the code of a file, one piece at a time.
///
/// ## Purpose
///
/// Swift and Metal share brackets, names and comments. Their parsers move through the code with
/// this type, which also remembers what they found and what nobody understood.
struct CodeReader {
  /// `Name` is a name together with its place.
  ///
  /// ## Purpose
  ///
  /// Carries both from the moment the name is read until the declaration is complete.
  struct Name {
    /// `text` is the name.
    ///
    /// `String`. Without backticks.
    let text: String

    /// `position` is where it stands.
    ///
    /// `SourcePosition`. The first character of the name.
    let position: SourcePosition
  }

  /// `code` holds the file without its comments.
  ///
  /// `[Token]`. In the order they are written.
  let code: [Token]

  /// `comments` holds the comments in front of each piece of code.
  ///
  /// `[[Token]]`. One entry for each place in ``code``, and one for the end of the file.
  private let comments: [[Token]]

  /// `place` is the piece of code that is read next.
  ///
  /// `Int`. A place in ``code``.
  var place = 0

  /// `imports` holds the imports found so far.
  ///
  /// `[SourceCode.Import]`. In the order they are written.
  var imports: [SourceCode.Import] = []

  /// `declaredNames` marks the names that belong to declarations.
  ///
  /// `Set<Int>`. Places in ``code``.
  var declaredNames: Set<Int> = []

  /// `documentedLines` marks the lines with documentation that belongs to a declaration.
  ///
  /// `Set<Int>`. Line numbers.
  private var documentedLines: Set<Int> = []

  /// `unknownCode` marks code that was not understood.
  ///
  /// `[SourcePosition]`. In the order it is written.
  private var unknownCode: [SourcePosition] = []

  /// `init(tokens:)` separates code and comments.
  ///
  /// - Parameter tokens: `[Token]`. All pieces of the file.
  init(tokens: [Token]) {
    var code: [Token] = []
    var comments: [[Token]] = [[]]
    for token in tokens {
      if token.kind == .documentation || token.kind == .comment {
        comments[code.count].append(token)
      } else {
        code.append(token)
        comments.append([])
      }
    }
    self.code = code
    self.comments = comments
  }

  /// `current` is the piece of code that is read next.
  ///
  /// `Token?`. `nil` at the end of the file.
  var current: Token? {
    place < code.count ? code[place] : nil
  }

  /// `file(with:)` puts together everything that was found.
  ///
  /// - Parameter declarations: `[Declaration]`. What the parser found, in order.
  /// - Returns: `SourceCode`. The parts of the file.
  func file(with declarations: [Declaration]) -> SourceCode {
    SourceCode(
      code: code,
      imports: imports,
      declarations: declarations,
      declaredNames: declaredNames,
      looseComments: comments.joined().filter { comment in
        comment.kind != .documentation || !comment.isFirstOnLine
          || !documentedLines.contains(comment.position.line)
      },
      unknownCode: unknownCode
    )
  }

  /// `isNext(_:)` tells if a certain operator or punctuation mark comes next.
  ///
  /// - Parameter symbol: `String`. The operator or mark.
  /// - Returns: `Bool`. `false` if the same text stands inside a string.
  func isNext(_ symbol: String) -> Bool {
    current?.kind == .symbol && current?.text == symbol
  }

  /// `isName(at:)` tells if a word stands at a place.
  ///
  /// - Parameter place: `Int`. A place in ``code``, or a place after its end.
  /// - Returns: `Bool`. `true` for words with and without backticks.
  func isName(at place: Int) -> Bool {
    place < code.count && (code[place].kind == .word || code[place].kind == .escapedWord)
  }

  /// `isSymbol(_:at:)` tells if one of several marks stands at a place.
  ///
  /// - Parameters:
  ///   - symbols: `Set<String>`. The operators or marks to look for.
  ///   - place: `Int`. A place in ``code``, or a place after its end.
  /// - Returns: `Bool`. `true` if one of them stands there.
  func isSymbol(_ symbols: Set<String>, at place: Int) -> Bool {
    place < code.count && code[place].kind == .symbol && symbols.contains(code[place].text)
  }

  /// `bracketChange(at:)` tells if a bracket opens or closes at a place.
  ///
  /// - Parameter place: `Int`. A place in ``code``.
  /// - Returns: `Int`. 1 if one opens, -1 if one closes, and 0 for everything else.
  func bracketChange(at place: Int) -> Int {
    guard code[place].kind == .symbol else { return 0 }
    return switch code[place].text.last {
    case "(", "[", "{": 1
    case ")", "]", "}": -1
    default: 0
    }
  }

  /// `angleChange(at:)` counts angle brackets, which surround generic types.
  ///
  /// - Parameter place: `Int`. A place in ``code``.
  /// - Returns: `Int`. How many open minus how many close. The arrow `->` does not count.
  func angleChange(at place: Int) -> Int {
    guard code[place].kind == .symbol, code[place].text != "->" else { return 0 }
    return code[place].text.reduce(0) { sum, character in
      switch character {
      case "<": sum + 1
      case ">": sum - 1
      default: sum
      }
    }
  }

  /// `takeDocumentation(before:)` finds the documentation directly above a place, and marks it as
  /// used.
  ///
  /// - Parameter place: `Int`. Where a declaration starts.
  /// - Returns: `[String]`. One text for each line, without the three slashes. Empty if there is an
  ///   empty line in between.
  mutating func takeDocumentation(before place: Int) -> [String] {
    var line = code[place].position.line
    var found: [String] = []
    for comment in comments[place].reversed() {
      line -= 1
      guard comment.kind == .documentation, comment.isFirstOnLine, comment.position.line == line
      else { break }
      found.append(String(comment.text.dropFirst(3)))
      documentedLines.insert(line)
    }
    return found.reversed()
  }

  /// `takeName()` reads a name and marks it as declared here.
  ///
  /// - Returns: `Name?`. The name, or `nil` if none comes next.
  mutating func takeName() -> Name? {
    guard let token = current, isName(at: place) || token.kind == .symbol else { return nil }
    declaredNames.insert(place)
    place += 1
    return Name(text: token.text, position: token.position)
  }

  /// `skipGroup()` moves past a pair of brackets and everything inside.
  mutating func skipGroup() {
    var depth = 0
    repeat {
      depth += bracketChange(at: place)
      place += 1
    } while depth > 0 && place < code.count
  }

  /// `skipUnknownCode(from:)` reports code that was not understood and moves to the next line.
  ///
  /// - Parameter start: `Int`. Where the code starts.
  mutating func skipUnknownCode(from start: Int) {
    unknownCode.append(code[start].position)
    place = max(place, start + 1)
    while let token = current, !token.isFirstOnLine, !isNext("}") {
      if bracketChange(at: place) > 0 {
        skipGroup()
      } else {
        place += 1
      }
    }
  }
}
