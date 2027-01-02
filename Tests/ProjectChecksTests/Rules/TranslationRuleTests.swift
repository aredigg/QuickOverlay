// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import ProjectChecks

/// `TranslationRuleTests` guards that every text can be translated, and that translators know what
/// it means.
@Suite struct TranslationRuleTests {
  /// `lines(in:usedBy:)` checks a catalog together with code of the same module.
  ///
  /// - Parameters:
  ///   - entry: `String`. One text in the catalog, as it is written in the file.
  ///   - code: `String`. The only Swift file in the module.
  /// - Returns: `[Int]`. The line of each finding in the catalog. The text begins in line 3.
  private func lines(in entry: String, usedBy code: String = "show(.openMedia)") -> [Int] {
    let catalog = "{\n\"strings\" : {\n\(entry)\n} }"
    let files = [
      ProjectFile(path: "Sources/Sample/Localizable.xcstrings", text: catalog),
      ProjectFile(path: "Sources/Sample/A.swift", text: code),
      ProjectFile(path: "Sources/Other/A.swift", text: "show(.noVideo)"),
    ]
    return TranslationRule().findings(in: Project(files: files))
      .filter { $0.path.hasSuffix("xcstrings") }.map(\.position.line)
  }

  /// `completeTextsPass(_:)` fails if a text that has everything is reported.
  ///
  /// - Parameter translations: `String`. The part of the entry that holds the languages.
  @Test(arguments: [
    #""en" : { "stringUnit" : { "state" : "translated", "value" : "Open Media…" } }"#,
    #"""
    "de" : { "stringUnit" : { "state" : "new", "value" : "" } },
    "en" : { "variations" : { "plural" : { "other" : { "stringUnit" : { "value" : "%lld videos" } } } } }
    """#,
  ])
  func completeTextsPass(_ translations: String) {
    let entry = """
      "openMedia" : { "comment" : "A command.", "extractionState" : "manual", "localizations" : {
      \(translations) } }
      """
    #expect(lines(in: entry).isEmpty)
    #expect(lines(in: entry, usedBy: "show(.openMedia(3))").isEmpty)
  }

  /// `incompleteTextsAreFound(_:_:_:_:)` fails if translators can get a text without an
  /// explanation, or if a text is written in a way that code cannot use.
  ///
  /// - Parameters:
  ///   - name: `String`. What the code calls the text.
  ///   - comment: `String`. The explanation for translators.
  ///   - state: `String`. Where the entry comes from.
  ///   - text: `String`. The English text.
  @Test(arguments: [
    ("Open Media…", "A command.", "manual", "Open Media…"),
    ("open.media", "A command.", "manual", "Open Media…"),
    ("OpenMedia", "A command.", "manual", "Open Media…"),
    ("openMedia", "A command.", "stale", "Open Media…"),
    ("openMedia", " ", "manual", "Open Media…"),
    ("openMedia", "A command.", "manual", ""),
  ])
  func incompleteTextsAreFound(_ name: String, _ comment: String, _ state: String, _ text: String) {
    let entry = """
      "\(name)" : { "comment" : "\(comment)", "extractionState" : "\(state)", "localizations" : {
      "en" : { "stringUnit" : { "state" : "translated", "value" : "\(text)" } } } }
      """
    #expect(lines(in: entry, usedBy: "show(.openMedia, .OpenMedia, .open.media)") == [3])
  }

  /// `missingPartsAreFound(_:)` fails if an entry passes because a part is not there at all.
  ///
  /// - Parameter entry: `String`. An entry that lacks the comment, the state or the English text.
  @Test(arguments: [
    #""extractionState" : "manual", "localizations" : { "en" : { "stringUnit" : { "value" : "A" } } }"#,
    #""comment" : "A.", "localizations" : { "en" : { "stringUnit" : { "value" : "A" } } }"#,
    #""comment" : "A.", "extractionState" : "manual""#,
    #""comment" : "A.", "extractionState" : "manual", "localizations" : { "de" : { "stringUnit" : { "value" : "A" } } }"#,
  ])
  func missingPartsAreFound(_ entry: String) {
    #expect(lines(in: "\"openMedia\" : { \(entry) }") == [3])
  }

  /// `unusedTextsAreFound(_:)` fails if translators can be asked for a text that nobody sees.
  ///
  /// - Parameter code: `String`. The code of the module. It does not use the text, although the
  ///   name appears in it.
  @Test(arguments: [
    "show(.openMediaFolder)", "let openMedia = 1", "/// `openMedia` is not used.\nfunc a() {}",
    "show(\".openMedia\")", "",
  ])
  func unusedTextsAreFound(_ code: String) {
    let entry = """
      "openMedia" : { "comment" : "A command.", "extractionState" : "manual", "localizations" : {
      "en" : { "stringUnit" : { "state" : "translated", "value" : "Open Media…" } } } }
      """
    #expect(lines(in: entry, usedBy: code) == [3])
  }

  /// `anotherModuleDoesNotCount()` fails if a text passes because another module has one with the
  /// same name.
  ///
  /// Each module sees only its own texts.
  @Test func anotherModuleDoesNotCount() {
    let entry = """
      "noVideo" : { "comment" : "A title.", "extractionState" : "manual", "localizations" : {
      "en" : { "stringUnit" : { "state" : "translated", "value" : "No Video" } } } }
      """
    #expect(lines(in: entry, usedBy: "func a() {}") == [3])
  }

  /// `kindsOfFilesNeedTexts(_:_:_:)` fails if the Finder would show the name of a file type in
  /// English only, or if translators can be asked for one that does not exist.
  ///
  /// macOS looks for these texts under the English name, in a catalog of its own. It does not find
  /// them in the one for the code. The name of the app belongs there too, or Xcode adds it.
  ///
  /// - Parameters:
  ///   - name: `String`. The name in the catalog.
  ///   - comment: `String`. The explanation for translators.
  ///   - expected: `[String]`. The files with a finding.
  @Test(
    arguments: [
      ("Sample Project", "A kind of file.", []), ("Sample Project", "", ["InfoPlist.xcstrings"]),
      ("Sample File", "A kind of file.", ["Info.plist", "InfoPlist.xcstrings"]),
      ("CFBundleName", "The name of the app.", ["Info.plist"]),
    ] as [(String, String, [String])])
  func kindsOfFilesNeedTexts(_ name: String, _ comment: String, _ expected: [String]) {
    let catalog = """
      { "strings" : {
      "\(name)" : { "comment" : "\(comment)", "extractionState" : "manual", "localizations" : {
      "en" : { "stringUnit" : { "state" : "translated", "value" : "\(name)" } } } } } }
      """
    let description = """
      <key>CFBundleTypeRole</key>
      <string>Editor</string>
      <key>CFBundleTypeName</key>
      <string>Sample Project</string>
      """
    for key in ["CFBundleTypeName", "UTTypeDescription"] {
      let files = [
        ProjectFile(
          path: "App/Info.plist", text: description.replacing("CFBundleTypeName", with: key)),
        ProjectFile(path: "App/InfoPlist.xcstrings", text: catalog),
      ]
      let findings = TranslationRule().findings(in: Project(files: files))
      #expect(findings.map(\.path) == expected.map { "App/\($0)" })
      let lines = ["Info.plist": 4, "InfoPlist.xcstrings": 2]
      #expect(findings.map(\.position.line) == expected.compactMap { lines[$0] })
      let misplaced = [files[0], ProjectFile(path: "App/Localizable.xcstrings", text: catalog)]
      let paths = TranslationRule().findings(in: Project(files: misplaced)).map(\.path)
      #expect(paths.contains("App/Info.plist"))
    }
  }

  /// `damagedCatalogsAreFound(_:)` fails if a catalog that cannot be read passes in silence.
  ///
  /// - Parameter entry: `String`. Something that does not belong into a catalog.
  @Test(arguments: ["\"openMedia\" : {", "\"openMedia\" : 1"])
  func damagedCatalogsAreFound(_ entry: String) {
    #expect(lines(in: entry) == [1])
  }

  /// `textsInCodeAreFound(_:)` fails if a text for the user can stand in the code of any module,
  /// where translators never see it.
  ///
  /// - Parameter code: `String`. One line of code.
  @Test(arguments: [
    "let text = String(localized: \"speed\")",
    "let text = String(localized: \"speed\", bundle: #bundle)",
    "let text = String(localized: \"%\")",
    "let text = LocalizedStringResource(\"speed\")",
    "let text = LocalizedStringKey(\"speed\")",
    "let text = String.LocalizationValue(\"speed\")",
    "ErrorExplanation(problem: \"The file was not found.\", reason: .a, advice: .b)",
    "let reason = \"The byte \\(position) does not fit.\"",
    "let title = \"Is it far?\"",
    "let command = \"Open Media…\"",
  ])
  func textsInCodeAreFound(_ code: String) {
    let text = "\n" + code
    #expect(Set(TranslationRule().lines(in: text, at: "Sources/Telemetry/A.swift")) == [2])
    #expect(Set(TranslationRule().lines(in: text, at: "App/A.swift")) == [2])
  }

  /// `textsInTheInterfaceAreFound(_:)` fails if a single word or a title can stand in the code of
  /// the interface.
  ///
  /// - Parameter code: `String`. One line of code.
  @Test(arguments: [
    "Text(\"speed\")", "Button(\"Open\") { }", "Label(\"play\", systemImage: \"play.fill\")",
    "view.help(\"Play\")", "view.accessibilityLabel(\"play the video\")",
    "Text(\"\\(count) videos\")", "Text(\"\"\"\n    Speed\n    \"\"\")",
  ])
  func textsInTheInterfaceAreFound(_ code: String) {
    for path in ["App/A.swift", "Sources/OverlayInterface/A.swift"] {
      #expect(TranslationRule().lines(in: code, at: path).first == 1, "\(path)")
    }
  }

  /// `otherLiteralsPass(_:)` fails if a literal that nobody reads has to be translated.
  ///
  /// - Parameter code: `String`. One line that is allowed in the interface.
  @Test(arguments: [
    "Text(.openMedia)", "Text(verbatim: \"QuickOverlay is a name.\")",
    "Image(systemName: \"play.fill\")", "let key = \"showsLibrary\"",
    "UTType(exportedAs: \"com.jackalworks.quickoverlay.project\")",
    "view.keyboardShortcut(\"J\")", "/// \"This is a sentence.\"", "Text(\"×\")",
    "let name = text.wholeMatch(of: /The file is .*/)",
  ])
  func otherLiteralsPass(_ code: String) {
    #expect(TranslationRule().lines(in: code, at: "Sources/OverlayInterface/A.swift").isEmpty)
  }

  /// `namesFromDevicesPass()` fails if what a camera or the Mac calls something has to be
  /// translated.
  ///
  /// These names are compared, not shown.
  @Test func namesFromDevicesPass() {
    let code = "let names = [\"Global Settings\", \"Hero6 Black\", \"com.apple.\"]"
    #expect(TranslationRule().lines(in: code, at: "Sources/Telemetry/A.swift").isEmpty)
  }

  /// `testsAndTheToolAreFree()` fails if a test cannot compare a text, or if the messages of this
  /// program, which only developers read, have to be translated.
  @Test func testsAndTheToolAreFree() {
    let code = "let text = \"The file was not found.\""
    for path in ["Tests/TelemetryTests/A.swift", "Sources/ProjectChecks/A.swift", "Package.swift"] {
      #expect(TranslationRule().lines(in: code, at: path).isEmpty, "\(path)")
    }
  }
}
