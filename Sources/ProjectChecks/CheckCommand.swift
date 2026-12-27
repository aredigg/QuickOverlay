// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// `CheckCommand` is the program that checks QuickOverlay's own rules.
///
/// ## Purpose
///
/// Finds broken rules that Apple's tools do not look for. Run it with `swift run ProjectChecks` in
/// the folder of the project.
@main struct CheckCommand {
  /// `rules` holds every rule that is checked.
  ///
  /// `[any ProjectRule]`. A new rule must be added here.
  private static let rules: [any ProjectRule] = [
    LicenseRule(), CommentRule(), DocumentationRule(), ConstructRule(), DependencyRule(),
    SystemAccessRule(), ErrorRule(), TranslationRule(), TestMacroRule(), UnusedDeclarationRule(),
    WorkListRule(), VersionRule(),
  ]

  /// `main()` checks the project in the current folder, writes one line for each fault, and ends
  /// the program.
  ///
  /// The program ends with code 0 if nothing is wrong, 1 if there are faults, and 2 if the project
  /// cannot be read.
  static func main() async {
    do {
      let root = URL(filePath: FileManager.default.currentDirectoryPath)
      let project = try await ProjectReader(root: root).read()
      let findings = await project.findings(breaking: rules)
      for finding in findings {
        print(finding)
      }
      let result = findings.isEmpty ? "No faults found." : "\(findings.count) faults found."
      print("\(project.files.count) files checked. \(result)")
      exit(findings.isEmpty ? 0 : 1)
    } catch {
      FileHandle.standardError.write(Data("error: \(error.localizedDescription)\n".utf8))
      exit(2)
    }
  }
}
