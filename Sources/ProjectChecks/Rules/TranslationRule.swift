// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// `TranslationRule` finds texts that cannot be translated, or that translators cannot understand.
///
/// ## Purpose
///
/// A text that is written directly in the code stays English in every language. Nobody who uses the
/// app in English would notice. The compiler finds texts that are missing in a catalog, and this
/// rule finds everything else.
struct TranslationRule: ProjectRule {
  /// `findings(in:)` looks at the app and its modules.
  ///
  /// - Parameter project: `Project`. Everything that is checked.
  /// - Returns: `[Finding]`. In the order of the files. Tests and this tool have no texts for
  ///   users.
  func findings(in project: Project) -> [Finding] {
    let files = project.files.filter { file in
      !file.isTest && file.module != nil && file.module != "ProjectChecks"
    }
    return files.flatMap { file in
      let module = files.filter { $0.module == file.module }
      return switch file.fileExtension {
      case "xcstrings": findings(inCatalog: file, usedBy: module)
      case "plist": findings(inDescription: file, of: module)
      default: findings(inCode: file)
      }
    }
  }

  /// `kinds(in:)` collects the types of files that an app describes to macOS.
  ///
  /// - Parameter file: `ProjectFile`. The description of the app.
  /// - Returns: `[(name: String, line: Int)]`. The English name of each type, as the Finder shows
  ///   it, and where it stands.
  private func kinds(in file: ProjectFile) -> [(name: String, line: Int)] {
    zip(file.lines, file.lines.dropFirst()).enumerated().compactMap { index, lines in
      guard lines.0.contains(/<key>(CFBundleTypeName|UTTypeDescription)</),
        let name = lines.1.firstMatch(of: /<string>(.+)</)?.1
      else { return nil }
      return (String(name), index + 2)
    }
  }

  /// `findings(inDescription:of:)` finds types of files that have a name in English only.
  ///
  /// macOS looks for other languages in the catalog `InfoPlist`, under the English name.
  ///
  /// - Parameters:
  ///   - file: `ProjectFile`. The description of the app.
  ///   - module: `[ProjectFile]`. All files of the app.
  /// - Returns: `[Finding]`. One for each name that is missing in the catalog.
  private func findings(inDescription file: ProjectFile, of module: [ProjectFile]) -> [Finding] {
    let catalogs = module.filter(isCatalogForMacOS).compactMap { catalog(in: $0) }
    return kinds(in: file).filter { kind in catalogs.allSatisfy { $0.strings[kind.name] == nil } }
      .map { kind in
        Finding(
          path: file.path, position: SourcePosition(line: kind.line, column: 1),
          message: "Add the name to the catalog `InfoPlist`, so that it can be translated.")
      }
  }

  /// `isCatalogForMacOS(_:)` tells whether macOS uses a catalog, and not the code.
  ///
  /// - Parameter file: `ProjectFile`. Any file.
  /// - Returns: `Bool`. `true` only for the catalog that macOS looks for.
  private func isCatalogForMacOS(_ file: ProjectFile) -> Bool {
    file.path.hasSuffix("/InfoPlist.xcstrings")
  }

  /// `catalog(in:)` reads a catalog.
  ///
  /// - Parameter file: `ProjectFile`. The file.
  /// - Returns: `TextCatalog?`. `nil` if it is damaged.
  private func catalog(in file: ProjectFile) -> TextCatalog? {
    try? JSONDecoder().decode(TextCatalog.self, from: Data(file.text.utf8))
  }

  /// `findings(inCatalog:usedBy:)` judges all texts of a module.
  ///
  /// The catalog for macOS can also hold the name of the app. If it does not, Xcode adds it there
  /// each time when somebody builds the app.
  ///
  /// - Parameters:
  ///   - file: `ProjectFile`. The catalog.
  ///   - users: `[ProjectFile]`. All files of the same module.
  /// - Returns: `[Finding]`. At most one for each text, in any order.
  private func findings(inCatalog file: ProjectFile, usedBy users: [ProjectFile]) -> [Finding] {
    guard let catalog = catalog(in: file) else {
      let start = SourcePosition(line: 1, column: 1)
      return [Finding(path: file.path, position: start, message: "The catalog cannot be read.")]
    }
    let isForMacOS = isCatalogForMacOS(file)
    let used = Set(
      users.flatMap { user in
        isForMacOS
          ? ["CFBundleName"] + kinds(in: user).map(\.name)
          : membersUsed(in: user.source?.code ?? [])
      })
    return catalog.strings.compactMap { name, entry in
      message(
        about: entry, name: isForMacOS ? nil : name, isUsed: used.contains(name)
      ).map {
        Finding(path: file.path, position: position(of: name, in: file), message: $0)
      }
    }
  }

  /// `membersUsed(in:)` collects all names that stand behind a dot.
  ///
  /// - Parameter code: `[Token]`. The whole file without comments.
  /// - Returns: `[String]`. In the order they are written.
  private func membersUsed(in code: [Token]) -> [String] {
    zip(code, code.dropFirst()).filter { $0.text == "." && $1.kind != .symbol }.map(\.1.text)
  }

  /// `message(about:name:isUsed:)` judges one text.
  ///
  /// - Parameters:
  ///   - entry: `TextCatalog.Entry`. What the catalog holds about it.
  ///   - name: `String?`. What the code calls it. `nil` if macOS uses it, and not the code.
  ///   - isUsed: `Bool`. `true` if somebody uses it.
  /// - Returns: `String?`. The first fault, or `nil` if there is none.
  private func message(about entry: TextCatalog.Entry, name: String?, isUsed: Bool) -> String? {
    let english = entry.localizations?["en"]
    if name?.wholeMatch(of: /[a-z][A-Za-z0-9]*/) == nil, name != nil {
      return "Give the text a name such as `openMedia`, so code can use it."
    } else if entry.extractionState != "manual" {
      return "Give the text the state `manual`, so that Xcode does not remove it."
    } else if entry.comment?.contains(where: \.isLetter) != true {
      return "Explain to translators where the text stands, and what its values are."
    } else if english == nil || english?.stringUnit?.value.isEmpty == true {
      return "Write the English text."
    } else {
      return isUsed ? nil : "Nothing in the module uses this text. Remove it."
    }
  }

  /// `position(of:in:)` finds a text in its catalog.
  ///
  /// - Parameters:
  ///   - name: `String`. What the catalog calls the text.
  ///   - file: `ProjectFile`. The catalog.
  /// - Returns: `SourcePosition`. The first line if the name is not written in the usual way.
  private func position(of name: String, in file: ProjectFile) -> SourcePosition {
    let line = file.lines.firstIndex { line in
      line.drop(while: \.isWhitespace).hasPrefix("\"\(name)\" :")
    }
    return SourcePosition(line: (line ?? 0) + 1, column: 1)
  }

  /// `findings(inCode:)` looks for texts that should be in a catalog.
  ///
  /// - Parameter file: `ProjectFile`. A file of any kind. Only Swift files can have findings.
  /// - Returns: `[Finding]`. In the order of the code.
  private func findings(inCode file: ProjectFile) -> [Finding] {
    let code = file.source?.code ?? []
    let isInterface = ["App", "OverlayInterface"].contains(file.module)
    return code.indices.filter { isText(at: $0, in: code, ofInterface: isInterface) }.map {
      Finding(
        path: file.path, position: code[$0].position,
        message: "Move the text into the catalog of the module, and use its name instead.")
    }
  }

  /// `isText(at:in:ofInterface:)` tells if a literal is something that the user reads.
  ///
  /// In the interface, this is almost every literal with words. Other modules also hold names from
  /// cameras and from the Mac, so only complete sentences count there.
  ///
  /// - Parameters:
  ///   - index: `Int`. The place to judge.
  ///   - code: `[Token]`. The whole file without comments.
  ///   - isInterface: `Bool`. `true` for modules with windows and menus.
  /// - Returns: `Bool`. `false` for everything that is not a literal, and for those that are marked
  ///   as `verbatim` because they are the same in all languages.
  private func isText(at index: Int, in code: [Token], ofInterface isInterface: Bool) -> Bool {
    let literal = code[index].text
    let isPattern = literal.contains(/^#*\//)
    guard code[index].kind == .text, !isPattern else { return false }
    let before = code[..<index].suffix(2).map(\.text)
    let caller = before.last == "(" ? before.first ?? "" : ""
    let hasWords = literal.contains(/\s\p{L}/)
    if before == ["localized", ":"] || caller.contains(/^Locali[sz]/) {
      return true
    } else if before == ["verbatim", ":"] || !literal.contains(where: \.isLetter) {
      return false
    } else if isInterface {
      return hasWords || caller.first?.isUppercase == true || literal.contains(/^#*"+\p{Lu}\p{Ll}/)
    } else {
      return hasWords && literal.contains(/[.?!…]"*#*$/)
    }
  }
}
