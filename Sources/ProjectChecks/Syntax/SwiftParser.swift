// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `SwiftParser` finds the declarations in a Swift file.
///
/// ## Purpose
///
/// Connects each declaration with its documentation, its parameters and its types. It reads only
/// what stands outside of method bodies.
struct SwiftParser: CodeParser {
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

  /// `reader` is the way through the code.
  ///
  /// `CodeReader`. Also keeps what was found.
  var reader: CodeReader

  /// `startsDeclaration(at:)` tells if a new declaration can start at a place.
  ///
  /// - Parameter place: `Int`. A place in ``code``.
  /// - Returns: `Bool`. `false` for words such as `package` when they are used as a name.
  private func startsDeclaration(at place: Int) -> Bool {
    let token = reader.code[place]
    switch token.kind {
    case .attribute:
      return true
    case .directive:
      return Self.conditions.contains(token.text)
    case .word where Self.reservedWords.contains(token.text):
      return true
    case .word where Self.modifiers.contains(token.text) || token.text == "actor":
      guard place + 1 < reader.code.count else { return false }
      let next = reader.code[place + 1]
      let isPartOfIt = next.kind == .attribute || reader.isName(at: place + 1)
      return (isPartOfIt && !next.isFirstOnLine) || (next.text == "(" && next.followsDirectly)
    default:
      return false
    }
  }

  /// `skipGenerics()` moves past generic parameters, if there are any.
  private mutating func skipGenerics() {
    guard reader.isSymbol(["<", "?<", "!<"], at: reader.place) else { return }
    var depth = 0
    repeat {
      depth += reader.angleChange(at: reader.place)
      reader.place += 1
    } while depth > 0 && reader.place < reader.code.count
  }

  /// `skipConditions()` moves past a `where` clause, if there is one.
  private mutating func skipConditions() {
    guard reader.current?.kind == .word, reader.current?.text == "where" else { return }
    reader.place += 1
    while let token = reader.current, !reader.isSymbol(["{", "}", ";"], at: reader.place) {
      if token.isFirstOnLine && startsDeclaration(at: reader.place) {
        return
      }
      reader.place += 1
    }
  }

  /// `skipValue(comma:)` moves past the value of a property, a parameter or a case.
  ///
  /// - Parameter comma: `CommaMeaning`. When a comma ends the value.
  private mutating func skipValue(comma: CommaMeaning) {
    let first = reader.place
    while let token = reader.current, !reader.isSymbol([")", "]", "}", ";"], at: reader.place) {
      if reader.isNext(",") && endsValue(comma, next: reader.place + 1) {
        return
      }
      if reader.place > first && token.isFirstOnLine
        && (startsDeclaration(at: reader.place) || startsStatement(at: reader.place))
      {
        return
      }
      if reader.bracketChange(at: reader.place) > 0 {
        reader.skipGroup()
      } else {
        reader.place += 1
      }
    }
  }

  /// `startsStatement(at:)` tells if a line cannot continue the value on the line above.
  ///
  /// - Parameter place: `Int`. The first place on a line, but not in the file.
  /// - Returns: `Bool`. `true` if the value above is complete and a new name, number or text
  ///   follows.
  private func startsStatement(at place: Int) -> Bool {
    let previous = reader.code[place - 1]
    let isComplete =
      switch previous.kind {
      case .word: !Self.wordsInsideValues.contains(previous.text)
      case .symbol: reader.bracketChange(at: place - 1) < 0
      default: true
      }
    let isNew =
      switch reader.code[place].kind {
      case .word: !Self.wordsInsideValues.contains(reader.code[place].text)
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
      labelCount(at: next) > 0 || reader.code[min(next, reader.code.count - 1)].kind == .attribute
    case .nextProperty: reader.isName(at: next) && reader.isSymbol([":", "="], at: next + 1)
    }
  }

  /// `labelCount(at:)` counts the names in front of a parameter's type.
  ///
  /// - Parameter place: `Int`. Where the parameter starts.
  /// - Returns: `Int`. 1 or 2, or 0 if only a type stands there.
  private func labelCount(at place: Int) -> Int {
    guard reader.isName(at: place) else { return 0 }
    if reader.isSymbol([":"], at: place + 1) {
      return 1
    }
    return reader.isName(at: place + 1) && reader.isSymbol([":"], at: place + 2) ? 2 : 0
  }

  /// `skipAttribute()` moves past an attribute and its arguments.
  private mutating func skipAttribute() {
    reader.place += 1
    if reader.current?.followsDirectly == true {
      skipGenerics()
    }
    if reader.isNext("("), reader.current?.followsDirectly == true {
      reader.skipGroup()
    }
  }

  /// `skipDirective()` moves past a condition, or past a macro and its content.
  private mutating func skipDirective() {
    let isCondition = reader.current.map { Self.conditions.contains($0.text) } ?? false
    reader.place += 1
    while let token = reader.current, !token.isFirstOnLine {
      if !isCondition && reader.bracketChange(at: reader.place) > 0 {
        reader.skipGroup()
      } else {
        reader.place += 1
      }
    }
  }

  /// `readType()` reads a type up to its end.
  ///
  /// - Returns: `String`. The type with single spaces and without attributes.
  private mutating func readType() -> String {
    let first = reader.place
    var text = ""
    var depth = 0
    while let token = reader.current {
      if depth == 0 && endsType(token, isFirst: reader.place == first) {
        break
      }
      if token.kind == .attribute {
        skipAttribute()
        continue
      }
      depth += reader.bracketChange(at: reader.place) + reader.angleChange(at: reader.place)
      if !text.isEmpty && !token.followsDirectly {
        text += " "
      }
      text += token.text
      reader.place += 1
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
  mutating func readDeclarations() -> [Declaration] {
    var found: [Declaration] = []
    while let token = reader.current, !reader.isNext("}") {
      if token.kind == .directive {
        skipDirective()
      } else if reader.isNext(";") {
        reader.place += 1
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
    let start = reader.place
    var attributes: [String] = []
    var modifiers: [String] = []
    while let token = reader.current {
      if token.kind == .attribute {
        attributes.append(
          String(token.text.drop { $0 == "@" }.split { ".:".contains($0) }.last ?? ""))
      } else if isModifier(at: reader.place) {
        modifiers.append(token.text)
      } else {
        break
      }
      skipAttribute()
    }
    guard var found = readAfterModifiers() else {
      reader.skipUnknownCode(from: start)
      return []
    }
    for index in found.indices {
      found[index].attributes = attributes
      found[index].modifiers = modifiers
      found[index].extent = start..<min(reader.place, reader.code.count)
    }
    if !found.isEmpty {
      found[0].documentation = reader.takeDocumentation(before: start)
    }
    return found
  }

  /// `isModifier(at:)` tells if a word belongs in front of a declaration.
  ///
  /// - Parameter place: `Int`. A place in ``code``.
  /// - Returns: `Bool`. `true` for `class` only when a member follows, as in `class func`.
  private func isModifier(at place: Int) -> Bool {
    guard reader.code[place].kind == .word else { return false }
    if reader.code[place].text == "class", reader.isName(at: place + 1) {
      let next = reader.code[place + 1].text
      return ["func", "var", "let", "subscript"].contains(next) || Self.modifiers.contains(next)
    }
    return Self.modifiers.contains(reader.code[place].text)
  }

  /// `readAfterModifiers()` reads the keyword and the rest of a declaration.
  ///
  /// - Returns: `[Declaration]?`. Empty for an import, and `nil` for unknown code.
  private mutating func readAfterModifiers() -> [Declaration]? {
    guard let keyword = reader.current, keyword.kind == .word else { return nil }
    reader.place += 1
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
      guard let kind = Self.typeKinds[keyword.text], let name = reader.takeName() else {
        return nil
      }
      return readMembers(of: Declaration(kind: kind, name: name.text, position: name.position))
    }
  }

  /// `readImport()` reads the name of an imported module.
  ///
  /// - Returns: `[Declaration]?`. Always empty, or `nil` if the name is missing.
  private mutating func readImport() -> [Declaration]? {
    if reader.isName(at: reader.place + 1) && !reader.code[reader.place + 1].isFirstOnLine {
      reader.place += 1
    }
    guard let module = reader.current, reader.isName(at: reader.place) else { return nil }
    reader.imports.append(SourceCode.Import(module: module.text, position: module.position))
    reader.place += 1
    while let token = reader.current, !token.isFirstOnLine, !reader.isNext(";") {
      reader.place += 1
    }
    return []
  }

  /// `readFunction()` reads a function, a method or an operator.
  ///
  /// - Returns: `[Declaration]?`. One function, or `nil` if the name is missing.
  private mutating func readFunction() -> [Declaration]? {
    let isOperator = reader.current?.kind == .symbol
    guard let name = reader.takeName() else { return nil }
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
    if reader.isSymbol(["?", "!"], at: reader.place) {
      reader.place += 1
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
    while let word = reader.current, ["async", "throws", "rethrows"].contains(word.text) {
      reader.place += 1
      if word.text == "throws" {
        declaration.thrownType = "any Error"
        if reader.isNext("(") {
          reader.place += 1
          declaration.thrownType = readType()
          reader.place += 1
        }
      }
    }
    if reader.isNext("->") {
      reader.place += 1
      declaration.type = readType()
    }
    skipConditions()
    if reader.isNext("{") {
      reader.skipGroup()
    }
  }

  /// `readParameters(namesAreLabels:)` reads the parameters between parentheses.
  ///
  /// - Parameter namesAreLabels: `Bool`. `true` if the caller writes a parameter's only name.
  /// - Returns: `[Declaration.Parameter]`. Empty if there are none.
  private mutating func readParameters(namesAreLabels: Bool) -> [Declaration.Parameter] {
    guard reader.isNext("(") else { return [] }
    reader.place += 1
    var found: [Declaration.Parameter] = []
    while let token = reader.current, !reader.isNext(")") {
      let start = reader.place
      if token.kind == .attribute {
        skipAttribute()
        continue
      }
      let count = labelCount(at: reader.place)
      let names = reader.code[reader.place..<(reader.place + count)].map(\.text)
      reader.declaredNames.formUnion(reader.place..<(reader.place + count))
      reader.place += count > 0 ? count + 1 : 0
      let type = readType()
      if reader.isNext("=") {
        skipValue(comma: .nextParameter)
      }
      if reader.isNext(",") {
        reader.place += 1
      }
      reader.place = max(reader.place, start + 1)
      found.append(
        Declaration.Parameter(
          label: count == 2 || namesAreLabels ? names.first ?? "_" : "_",
          name: names.last == "_" ? nil : names.last,
          type: type
        ))
    }
    reader.place += 1
    return found
  }

  /// `readProperties()` reads one or more properties after `let` or `var`.
  ///
  /// - Returns: `[Declaration]?`. One for each name, or `nil` if there is no name.
  private mutating func readProperties() -> [Declaration]? {
    var found: [Declaration] = []
    repeat {
      reader.place += found.isEmpty ? 0 : 1
      let names = takePattern()
      guard !names.isEmpty else { return nil }
      var type: String?
      if reader.isNext(":") {
        reader.place += 1
        type = readType()
      }
      if reader.isNext("=") {
        skipValue(comma: .nextProperty)
      }
      if reader.isNext("{") {
        reader.skipGroup()
      }
      for name in names {
        var property = Declaration(kind: .property, name: name.text, position: name.position)
        property.type = type
        found.append(property)
      }
    } while reader.isNext(",")
    return found
  }

  /// `takePattern()` reads the name of a property, or several names in parentheses.
  ///
  /// - Returns: `[CodeReader.Name]`. Empty if there is no name.
  private mutating func takePattern() -> [CodeReader.Name] {
    guard reader.isNext("(") else {
      return reader.isName(at: reader.place) ? reader.takeName().map { [$0] } ?? [] : []
    }
    var names: [CodeReader.Name] = []
    reader.place += 1
    while reader.current != nil && !reader.isNext(")") {
      if reader.isName(at: reader.place), let name = reader.takeName() {
        names.append(name)
      } else {
        reader.place += 1
      }
    }
    reader.place += 1
    return names
  }

  /// `readCases()` reads one or more cases after `case`.
  ///
  /// - Returns: `[Declaration]?`. One for each case, or `nil` if there is no name.
  private mutating func readCases() -> [Declaration]? {
    var found: [Declaration] = []
    repeat {
      reader.place += found.isEmpty ? 0 : 1
      guard reader.isName(at: reader.place), let name = reader.takeName() else { return nil }
      var item = Declaration(kind: .enumerationCase, name: name.text, position: name.position)
      item.parameters = readParameters(namesAreLabels: true)
      if reader.isNext("=") {
        skipValue(comma: .nextCase)
      }
      found.append(item)
    } while reader.isNext(",")
    return found
  }

  /// `readTypeName(_:)` reads a type alias or an associated type.
  ///
  /// - Parameter keyword: `Token`. The word it starts with.
  /// - Returns: `[Declaration]?`. One declaration, or `nil` if the name is missing.
  private mutating func readTypeName(_ keyword: Token) -> [Declaration]? {
    guard reader.isName(at: reader.place), let name = reader.takeName() else { return nil }
    var found = Declaration(
      kind: keyword.text == "typealias" ? .typeAlias : .associatedType, name: name.text,
      position: name.position)
    skipGenerics()
    found.inheritedTypes = readInheritedTypes()
    if reader.isNext("=") {
      reader.place += 1
      found.type = readType()
    }
    skipConditions()
    return [found]
  }

  /// `readInheritedTypes()` reads the superclass and the protocols after a colon.
  ///
  /// - Returns: `[String]`. Empty if there is no colon.
  private mutating func readInheritedTypes() -> [String] {
    guard reader.isNext(":") else { return [] }
    var types: [String] = []
    repeat {
      reader.place += 1
      types.append(readType())
    } while reader.isNext(",")
    return types
  }

  /// `readExtension()` reads an extension and its members.
  ///
  /// - Returns: `[Declaration]?`. One extension, or `nil` if the type is missing.
  private mutating func readExtension() -> [Declaration]? {
    guard let first = reader.current, reader.isName(at: reader.place) || reader.isNext("[") else {
      return nil
    }
    let start = reader.place
    let name = readType()
    reader.declaredNames.formUnion(start..<reader.place)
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
    guard reader.isNext("{") else { return nil }
    reader.place += 1
    declaration.members = readDeclarations()
    reader.place += 1
    return [declaration]
  }
}
