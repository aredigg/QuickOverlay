// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `SwiftParser` finds the declarations in a Swift file.
///
/// ## Purpose
///
/// Connects each declaration with its documentation, its parameters and its types. It reads only
/// what stands outside of method bodies. Code that it does not understand is reported, so that
/// nothing escapes the checks in silence.
struct SwiftParser {
  /// `Name` is a name together with its place.
  ///
  /// ## Purpose
  ///
  /// Carries both from the moment the name is read until the declaration is complete.
  private struct Name {
    /// `text` is the name.
    ///
    /// `String`. Without backticks.
    let text: String

    /// `position` is where it stands.
    ///
    /// `SourcePosition`. The first character of the name.
    let position: SourcePosition
  }

  /// `CommaMeaning` tells what a comma after a value stands for.
  ///
  /// ## Purpose
  ///
  /// Keeps commas in `Dictionary<String, Int>()` apart from commas that end a value.
  private enum CommaMeaning {
    /// `nextCase` means that every comma ends the value.
    case nextCase

    /// `nextParameter` means that a comma ends the value if a labeled parameter follows.
    case nextParameter

    /// `nextProperty` means that a comma ends the value if another property follows.
    case nextProperty
  }

  /// `conditions` holds the directives that choose between pieces of code.
  ///
  /// `Set<String>`. The code between them is read as usual.
  private static let conditions: Set<String> = ["#if", "#elseif", "#else", "#endif"]

  /// `reservedWords` holds the keywords that always start a declaration.
  ///
  /// `Set<String>`. None of them can stand at the start of a line inside a value.
  private static let reservedWords: Set<String> = [
    "associatedtype", "case", "class", "deinit", "enum", "extension", "fileprivate", "func",
    "import", "init", "internal", "let", "operator", "precedencegroup", "private", "protocol",
    "public", "static", "struct", "subscript", "typealias", "var",
  ]

  /// `modifiers` holds the words that can stand in front of a declaration.
  ///
  /// `Set<String>`. The word `class` has rules of its own.
  private static let modifiers: Set<String> = [
    "borrowing", "consuming", "convenience", "distributed", "dynamic", "fileprivate", "final",
    "indirect", "infix", "internal", "isolated", "lazy", "mutating", "nonisolated", "nonmutating",
    "open", "optional", "override", "package", "postfix", "prefix", "private", "public",
    "required", "static", "unowned", "weak",
  ]

  /// `wordsInsideValues` holds the keywords that need another word after them or before them.
  ///
  /// `Set<String>`. A value is not finished before or after one of these.
  private static let wordsInsideValues: Set<String> = [
    "any", "as", "await", "consume", "copy", "each", "else", "if", "in", "is", "repeat", "some",
    "switch", "try", "unsafe",
  ]

  /// `typeKinds` connects the keywords for types with their kinds.
  ///
  /// `[String: Declaration.Kind]`. Extensions are read separately.
  private static let typeKinds: [String: Declaration.Kind] = [
    "actor": .actor, "class": .class, "enum": .enumeration, "protocol": .protocol,
    "struct": .structure,
  ]

  /// `code` holds the file without its comments.
  ///
  /// `[Token]`. In the order they are written.
  private let code: [Token]

  /// `comments` holds the comments in front of each piece of code.
  ///
  /// `[[Token]]`. One entry for each place in ``code``, and one for the end of the file.
  private let comments: [[Token]]

  /// `place` is the piece of code that is read next.
  ///
  /// `Int`. A place in ``code``.
  private var place = 0

  /// `imports` holds the imports found so far.
  ///
  /// `[SwiftFile.Import]`. In the order they are written.
  private var imports: [SwiftFile.Import] = []

  /// `declaredNames` marks the names that belong to declarations.
  ///
  /// `Set<Int>`. Places in ``code``.
  private var declaredNames: Set<Int> = []

  /// `documentedLines` marks the lines with documentation that belongs to a declaration.
  ///
  /// `Set<Int>`. Line numbers.
  private var documentedLines: Set<Int> = []

  /// `unknownCode` marks code that was not understood.
  ///
  /// `[SourcePosition]`. In the order it is written.
  private var unknownCode: [SourcePosition] = []

  /// `file(from:)` takes the text of a Swift file apart.
  ///
  /// - Parameter text: `String`. The whole content of the file.
  /// - Returns: `SwiftFile`. The parts of the file.
  static func file(from text: String) -> SwiftFile {
    var parser = SwiftParser(tokens: SwiftLexer.tokens(in: text))
    var declarations = parser.readDeclarations()
    while let surplus = parser.current {
      parser.unknownCode.append(surplus.position)
      parser.place += 1
      declarations += parser.readDeclarations()
    }
    return SwiftFile(
      code: parser.code,
      imports: parser.imports,
      declarations: declarations,
      declaredNames: parser.declaredNames,
      looseComments: parser.comments.joined().filter { comment in
        comment.kind != .documentation || !comment.isFirstOnLine
          || !parser.documentedLines.contains(comment.position.line)
      },
      unknownCode: parser.unknownCode
    )
  }

  /// `init(tokens:)` separates code and comments.
  ///
  /// - Parameter tokens: `[Token]`. All pieces of the file.
  private init(tokens: [Token]) {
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
  private var current: Token? {
    place < code.count ? code[place] : nil
  }

  /// `isNext(_:)` tells if a certain operator or punctuation mark comes next.
  ///
  /// - Parameter symbol: `String`. The operator or mark.
  /// - Returns: `Bool`. `false` if the same text stands inside a string.
  private func isNext(_ symbol: String) -> Bool {
    current?.kind == .symbol && current?.text == symbol
  }

  /// `isName(at:)` tells if a word stands at a place.
  ///
  /// - Parameter place: `Int`. A place in ``code``, or a place after its end.
  /// - Returns: `Bool`. `true` for words with and without backticks.
  private func isName(at place: Int) -> Bool {
    place < code.count && (code[place].kind == .word || code[place].kind == .escapedWord)
  }

  /// `isSymbol(_:at:)` tells if one of several marks stands at a place.
  ///
  /// - Parameters:
  ///   - symbols: `Set<String>`. The operators or marks to look for.
  ///   - place: `Int`. A place in ``code``, or a place after its end.
  /// - Returns: `Bool`. `true` if one of them stands there.
  private func isSymbol(_ symbols: Set<String>, at place: Int) -> Bool {
    place < code.count && code[place].kind == .symbol && symbols.contains(code[place].text)
  }

  /// `bracketChange(at:)` tells if a bracket opens or closes at a place.
  ///
  /// - Parameter place: `Int`. A place in ``code``.
  /// - Returns: `Int`. 1 if one opens, -1 if one closes, and 0 for everything else.
  private func bracketChange(at place: Int) -> Int {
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
  private func angleChange(at place: Int) -> Int {
    guard code[place].kind == .symbol, code[place].text != "->" else { return 0 }
    return code[place].text.reduce(0) { sum, character in
      switch character {
      case "<": sum + 1
      case ">": sum - 1
      default: sum
      }
    }
  }

  /// `startsDeclaration(at:)` tells if a new declaration can start at a place.
  ///
  /// - Parameter place: `Int`. A place in ``code``.
  /// - Returns: `Bool`. `false` for words such as `package` when they are used as a name.
  private func startsDeclaration(at place: Int) -> Bool {
    let token = code[place]
    switch token.kind {
    case .attribute:
      return true
    case .directive:
      return Self.conditions.contains(token.text)
    case .word where Self.reservedWords.contains(token.text):
      return true
    case .word where Self.modifiers.contains(token.text) || token.text == "actor":
      guard place + 1 < code.count else { return false }
      let next = code[place + 1]
      let isPartOfIt = next.kind == .attribute || isName(at: place + 1)
      return (isPartOfIt && !next.isFirstOnLine) || (next.text == "(" && next.followsDirectly)
    default:
      return false
    }
  }

  /// `documentation(before:)` finds the documentation directly above a place.
  ///
  /// - Parameter place: `Int`. Where a declaration starts.
  /// - Returns: `[Token]`. One comment for each line, from top to bottom. Empty if there is an
  ///   empty line in between.
  private func documentation(before place: Int) -> [Token] {
    var line = code[place].position.line
    var found: [Token] = []
    for comment in comments[place].reversed() {
      line -= 1
      guard comment.kind == .documentation, comment.isFirstOnLine, comment.position.line == line
      else { break }
      found.append(comment)
    }
    return found.reversed()
  }

  /// `takeName()` reads a name and marks it as declared here.
  ///
  /// - Returns: `Name?`. The name, or `nil` if none comes next.
  private mutating func takeName() -> Name? {
    guard let token = current, isName(at: place) || token.kind == .symbol else { return nil }
    declaredNames.insert(place)
    place += 1
    return Name(text: token.text, position: token.position)
  }

  /// `skipGroup()` moves past a pair of brackets and everything inside.
  private mutating func skipGroup() {
    var depth = 0
    repeat {
      depth += bracketChange(at: place)
      place += 1
    } while depth > 0 && place < code.count
  }

  /// `skipGenerics()` moves past generic parameters, if there are any.
  private mutating func skipGenerics() {
    guard isSymbol(["<", "?<", "!<"], at: place) else { return }
    var depth = 0
    repeat {
      depth += angleChange(at: place)
      place += 1
    } while depth > 0 && place < code.count
  }

  /// `skipConditions()` moves past a `where` clause, if there is one.
  private mutating func skipConditions() {
    guard current?.kind == .word, current?.text == "where" else { return }
    place += 1
    while let token = current, !isSymbol(["{", "}", ";"], at: place) {
      if token.isFirstOnLine && startsDeclaration(at: place) {
        return
      }
      place += 1
    }
  }

  /// `skipValue(comma:)` moves past the value of a property, a parameter or a case.
  ///
  /// - Parameter comma: `CommaMeaning`. When a comma ends the value.
  private mutating func skipValue(comma: CommaMeaning) {
    let first = place
    while let token = current, !isSymbol([")", "]", "}", ";"], at: place) {
      if isNext(",") && endsValue(comma, next: place + 1) {
        return
      }
      if place > first && token.isFirstOnLine
        && (startsDeclaration(at: place) || startsStatement(at: place))
      {
        return
      }
      if bracketChange(at: place) > 0 {
        skipGroup()
      } else {
        place += 1
      }
    }
  }

  /// `startsStatement(at:)` tells if a line cannot continue the value on the line above.
  ///
  /// - Parameter place: `Int`. The first place on a line, but not in the file.
  /// - Returns: `Bool`. `true` if the value above is complete and a new name, number or text
  ///   follows.
  private func startsStatement(at place: Int) -> Bool {
    let previous = code[place - 1]
    let isComplete =
      switch previous.kind {
      case .word: !Self.wordsInsideValues.contains(previous.text)
      case .symbol: bracketChange(at: place - 1) < 0
      default: true
      }
    let isNew =
      switch code[place].kind {
      case .word: !Self.wordsInsideValues.contains(code[place].text)
      case .symbol: false
      default: true
      }
    return isComplete && isNew
  }

  /// `endsValue(_:next:)` tells if a comma ends a value.
  ///
  /// - Parameters:
  ///   - comma: `CommaMeaning`. What the comma can stand for.
  ///   - next: `Int`. The place after the comma.
  /// - Returns: `Bool`. `false` if the comma is part of the value.
  private func endsValue(_ comma: CommaMeaning, next: Int) -> Bool {
    switch comma {
    case .nextCase: true
    case .nextParameter:
      labelCount(at: next) > 0 || code[min(next, code.count - 1)].kind == .attribute
    case .nextProperty: isName(at: next) && isSymbol([":", "="], at: next + 1)
    }
  }

  /// `labelCount(at:)` counts the names in front of a parameter's type.
  ///
  /// - Parameter place: `Int`. Where the parameter starts.
  /// - Returns: `Int`. 1 or 2, or 0 if only a type stands there.
  private func labelCount(at place: Int) -> Int {
    guard isName(at: place) else { return 0 }
    if isSymbol([":"], at: place + 1) {
      return 1
    }
    return isName(at: place + 1) && isSymbol([":"], at: place + 2) ? 2 : 0
  }

  /// `skipAttribute()` moves past an attribute and its arguments.
  private mutating func skipAttribute() {
    place += 1
    if current?.followsDirectly == true {
      skipGenerics()
    }
    if isNext("("), current?.followsDirectly == true {
      skipGroup()
    }
  }

  /// `skipDirective()` moves past a condition, or past a macro and its content.
  private mutating func skipDirective() {
    let isCondition = current.map { Self.conditions.contains($0.text) } ?? false
    place += 1
    while let token = current, !token.isFirstOnLine {
      if !isCondition && bracketChange(at: place) > 0 {
        skipGroup()
      } else {
        place += 1
      }
    }
  }

  /// `readType()` reads a type up to its end.
  ///
  /// - Returns: `String`. The type with single spaces and without attributes.
  private mutating func readType() -> String {
    let first = place
    var text = ""
    var depth = 0
    while let token = current {
      if depth == 0 && endsType(token, isFirst: place == first) {
        break
      }
      if token.kind == .attribute {
        skipAttribute()
        continue
      }
      depth += bracketChange(at: place) + angleChange(at: place)
      if !text.isEmpty && !token.followsDirectly {
        text += " "
      }
      text += token.text
      place += 1
    }
    return text
  }

  /// `endsType(_:isFirst:)` tells if a type is finished.
  ///
  /// - Parameters:
  ///   - token: `Token`. The piece of code that comes next, outside of all brackets.
  ///   - isFirst: `Bool`. `true` if nothing of the type has been read yet.
  /// - Returns: `Bool`. `true` if the piece is not part of the type.
  private func endsType(_ token: Token, isFirst: Bool) -> Bool {
    if token.kind == .symbol && [")", "]", "}", "{", ",", ";", ":", "="].contains(token.text) {
      return true
    }
    if token.kind == .word && token.text == "where" {
      return true
    }
    return token.isFirstOnLine && !isFirst && !["->", "&", "."].contains(token.text)
  }

  /// `readDeclarations()` reads everything up to the end of a type or the file.
  ///
  /// - Returns: `[Declaration]`. In the order they are written.
  private mutating func readDeclarations() -> [Declaration] {
    var found: [Declaration] = []
    while let token = current, !isNext("}") {
      if token.kind == .directive {
        skipDirective()
      } else if isNext(";") {
        place += 1
      } else {
        found += readDeclaration()
      }
    }
    return found
  }

  /// `readDeclaration()` reads one declaration with its documentation, or several with one keyword.
  ///
  /// - Returns: `[Declaration]`. Documentation belongs to the first one. Empty for an import and
  ///   for unknown code.
  private mutating func readDeclaration() -> [Declaration] {
    let start = place
    let documentation = documentation(before: start)
    var attributes: [String] = []
    var modifiers: [String] = []
    while let token = current {
      if token.kind == .attribute {
        attributes.append(
          String(token.text.drop { $0 == "@" }.split { ".:".contains($0) }.last ?? ""))
      } else if isModifier(at: place) {
        modifiers.append(token.text)
      } else {
        break
      }
      skipAttribute()
    }
    guard var found = readAfterModifiers() else {
      skipUnknownCode(from: start)
      return []
    }
    for index in found.indices {
      found[index].attributes = attributes
      found[index].modifiers = modifiers
      found[index].extent = start..<min(place, code.count)
    }
    if !found.isEmpty {
      found[0].documentation = documentation.map { String($0.text.dropFirst(3)) }
      documentedLines.formUnion(documentation.map(\.position.line))
    }
    return found
  }

  /// `isModifier(at:)` tells if a word belongs in front of a declaration.
  ///
  /// - Parameter place: `Int`. A place in ``code``.
  /// - Returns: `Bool`. `true` for `class` only when a member follows, as in `class func`.
  private func isModifier(at place: Int) -> Bool {
    guard code[place].kind == .word else { return false }
    if code[place].text == "class", isName(at: place + 1) {
      let next = code[place + 1].text
      return ["func", "var", "let", "subscript"].contains(next) || Self.modifiers.contains(next)
    }
    return Self.modifiers.contains(code[place].text)
  }

  /// `skipUnknownCode(from:)` reports code that was not understood and moves to the next line.
  ///
  /// - Parameter start: `Int`. Where the code starts.
  private mutating func skipUnknownCode(from start: Int) {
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

  /// `readAfterModifiers()` reads the keyword and the rest of a declaration.
  ///
  /// - Returns: `[Declaration]?`. Empty for an import, and `nil` for unknown code.
  private mutating func readAfterModifiers() -> [Declaration]? {
    guard let keyword = current, keyword.kind == .word else { return nil }
    place += 1
    switch keyword.text {
    case "import":
      return readImport()
    case "func":
      return readFunction()
    case "init", "deinit", "subscript":
      return readUnnamed(keyword)
    case "let", "var":
      return readProperties()
    case "case":
      return readCases()
    case "typealias", "associatedtype":
      return readTypeName(keyword)
    case "extension":
      return readExtension()
    default:
      guard let kind = Self.typeKinds[keyword.text], let name = takeName() else { return nil }
      return readMembers(of: Declaration(kind: kind, name: name.text, position: name.position))
    }
  }

  /// `readImport()` reads the name of an imported module.
  ///
  /// - Returns: `[Declaration]?`. Always empty, or `nil` if the name is missing.
  private mutating func readImport() -> [Declaration]? {
    if isName(at: place + 1) && !code[place + 1].isFirstOnLine {
      place += 1
    }
    guard let module = current, isName(at: place) else { return nil }
    imports.append(SwiftFile.Import(module: module.text, position: module.position))
    place += 1
    while let token = current, !token.isFirstOnLine, !isNext(";") {
      place += 1
    }
    return []
  }

  /// `readFunction()` reads a function, a method or an operator.
  ///
  /// - Returns: `[Declaration]?`. One function, or `nil` if the name is missing.
  private mutating func readFunction() -> [Declaration]? {
    let isOperator = current?.kind == .symbol
    guard let name = takeName() else { return nil }
    var function = Declaration(kind: .function, name: name.text, position: name.position)
    readSignature(of: &function, namesAreLabels: !isOperator)
    return [function]
  }

  /// `readUnnamed(_:)` reads an initializer, a deinitializer or a subscript.
  ///
  /// - Parameter keyword: `Token`. The word it starts with, which also serves as its name.
  /// - Returns: `[Declaration]?`. Always one declaration.
  private mutating func readUnnamed(_ keyword: Token) -> [Declaration]? {
    let kinds: [String: Declaration.Kind] = ["init": .initializer, "deinit": .deinitializer]
    var found = Declaration(
      kind: kinds[keyword.text] ?? .subscript, name: keyword.text, position: keyword.position)
    if isSymbol(["?", "!"], at: place) {
      place += 1
    }
    readSignature(of: &found, namesAreLabels: found.kind != .subscript)
    return [found]
  }

  /// `readSignature(of:namesAreLabels:)` reads parameters, errors and result, and skips the body.
  ///
  /// - Parameters:
  ///   - declaration: `inout Declaration`. Receives what is found.
  ///   - namesAreLabels: `Bool`. `false` where a single name is not written by the caller, as in
  ///     operators and subscripts.
  private mutating func readSignature(of declaration: inout Declaration, namesAreLabels: Bool) {
    skipGenerics()
    declaration.parameters = readParameters(namesAreLabels: namesAreLabels)
    while let word = current, ["async", "throws", "rethrows"].contains(word.text) {
      place += 1
      if word.text == "throws" {
        declaration.thrownType = "any Error"
        if isNext("(") {
          place += 1
          declaration.thrownType = readType()
          place += 1
        }
      }
    }
    if isNext("->") {
      place += 1
      declaration.type = readType()
    }
    skipConditions()
    if isNext("{") {
      skipGroup()
    }
  }

  /// `readParameters(namesAreLabels:)` reads the parameters between parentheses.
  ///
  /// - Parameter namesAreLabels: `Bool`. `true` if the caller writes a parameter's only name.
  /// - Returns: `[Declaration.Parameter]`. Empty if there are none.
  private mutating func readParameters(namesAreLabels: Bool) -> [Declaration.Parameter] {
    guard isNext("(") else { return [] }
    place += 1
    var found: [Declaration.Parameter] = []
    while let token = current, !isNext(")") {
      let start = place
      if token.kind == .attribute {
        skipAttribute()
        continue
      }
      let count = labelCount(at: place)
      let names = code[place..<(place + count)].map(\.text)
      declaredNames.formUnion(place..<(place + count))
      place += count > 0 ? count + 1 : 0
      let type = readType()
      if isNext("=") {
        skipValue(comma: .nextParameter)
      }
      if isNext(",") {
        place += 1
      }
      place = max(place, start + 1)
      found.append(
        Declaration.Parameter(
          label: count == 2 || namesAreLabels ? names.first ?? "_" : "_",
          name: names.last == "_" ? nil : names.last,
          type: type
        ))
    }
    place += 1
    return found
  }

  /// `readProperties()` reads one or more properties after `let` or `var`.
  ///
  /// - Returns: `[Declaration]?`. One for each name, or `nil` if there is no name.
  private mutating func readProperties() -> [Declaration]? {
    var found: [Declaration] = []
    repeat {
      place += found.isEmpty ? 0 : 1
      let names = takePattern()
      guard !names.isEmpty else { return nil }
      var type: String?
      if isNext(":") {
        place += 1
        type = readType()
      }
      if isNext("=") {
        skipValue(comma: .nextProperty)
      }
      if isNext("{") {
        skipGroup()
      }
      for name in names {
        var property = Declaration(kind: .property, name: name.text, position: name.position)
        property.type = type
        found.append(property)
      }
    } while isNext(",")
    return found
  }

  /// `takePattern()` reads the name of a property, or several names in parentheses.
  ///
  /// - Returns: `[Name]`. Empty if there is no name.
  private mutating func takePattern() -> [Name] {
    guard isNext("(") else {
      return isName(at: place) ? takeName().map { [$0] } ?? [] : []
    }
    var names: [Name] = []
    place += 1
    while current != nil && !isNext(")") {
      if isName(at: place), let name = takeName() {
        names.append(name)
      } else {
        place += 1
      }
    }
    place += 1
    return names
  }

  /// `readCases()` reads one or more cases after `case`.
  ///
  /// - Returns: `[Declaration]?`. One for each case, or `nil` if there is no name.
  private mutating func readCases() -> [Declaration]? {
    var found: [Declaration] = []
    repeat {
      place += found.isEmpty ? 0 : 1
      guard isName(at: place), let name = takeName() else { return nil }
      var item = Declaration(kind: .enumerationCase, name: name.text, position: name.position)
      item.parameters = readParameters(namesAreLabels: true)
      if isNext("=") {
        skipValue(comma: .nextCase)
      }
      found.append(item)
    } while isNext(",")
    return found
  }

  /// `readTypeName(_:)` reads a type alias or an associated type.
  ///
  /// - Parameter keyword: `Token`. The word it starts with.
  /// - Returns: `[Declaration]?`. One declaration, or `nil` if the name is missing.
  private mutating func readTypeName(_ keyword: Token) -> [Declaration]? {
    guard isName(at: place), let name = takeName() else { return nil }
    var found = Declaration(
      kind: keyword.text == "typealias" ? .typeAlias : .associatedType, name: name.text,
      position: name.position)
    skipGenerics()
    found.inheritedTypes = readInheritedTypes()
    if isNext("=") {
      place += 1
      found.type = readType()
    }
    skipConditions()
    return [found]
  }

  /// `readInheritedTypes()` reads the superclass and the protocols after a colon.
  ///
  /// - Returns: `[String]`. Empty if there is no colon.
  private mutating func readInheritedTypes() -> [String] {
    guard isNext(":") else { return [] }
    var types: [String] = []
    repeat {
      place += 1
      types.append(readType())
    } while isNext(",")
    return types
  }

  /// `readExtension()` reads an extension and its members.
  ///
  /// - Returns: `[Declaration]?`. One extension, or `nil` if the type is missing.
  private mutating func readExtension() -> [Declaration]? {
    guard let first = current, isName(at: place) || isNext("[") else { return nil }
    let start = place
    let name = readType()
    declaredNames.formUnion(start..<place)
    return readMembers(of: Declaration(kind: .extension, name: name, position: first.position))
  }

  /// `readMembers(of:)` reads the rest of a type or an extension.
  ///
  /// - Parameter declaration: `Declaration`. What has been read so far.
  /// - Returns: `[Declaration]?`. The complete declaration, or `nil` if it has no braces.
  private mutating func readMembers(of declaration: Declaration) -> [Declaration]? {
    var declaration = declaration
    skipGenerics()
    declaration.inheritedTypes = readInheritedTypes()
    skipConditions()
    guard isNext("{") else { return nil }
    place += 1
    declaration.members = readDeclarations()
    place += 1
    return [declaration]
  }
}
