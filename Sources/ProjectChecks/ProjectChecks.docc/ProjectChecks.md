# ``ProjectChecks``

A program that checks QuickOverlay's own rules, where Apple's tools do not.

## Overview

Run it in the folder of the project:

```sh
swift run ProjectChecks
```

All rules for code apply to Swift and to Metal. The program writes one line for each fault, in the same form as the compiler. The exit code is 0 if nothing is wrong, 1 if there are faults, and 2 if the project cannot be read. The program is not part of the app.

| Rule | Finds |
|---|---|
| ``LicenseRule`` | Source files without the license notice at the top |
| ``CommentRule`` | Comments that do not document a declaration |
| ``DocumentationRule`` | Declarations without complete documentation, also private ones and tests |
| ``ConstructRule`` | Code for older systems, silenced warnings, forced unwraps, and other programs being started. Only the real disk for tests may use macOS's own tool |
| ``DependencyRule`` | Packages, scripts and libraries from others, and frameworks in the wrong module |
| ``SystemAccessRule`` | Code that reaches files, the internet or the time without the protocols that tests can replace |
| ``ErrorRule`` | Errors without a message for the user, and public functions that do not say which errors they have |
| ``TranslationRule`` | Texts for the user that are written in the code, and texts in a catalog that translators would not understand or that nothing uses |
| ``TestMacroRule`` | Checks of a test inside a closure, where Swift 6.4 can run the wrong code |
| ``UnusedDeclarationRule`` | Declarations that nothing uses, or that only tests use |
| ``WorkListRule`` | Marks in `Todo.md` that are missing or in the wrong order |
| ``VersionRule`` | A version that does not follow the phase in `Todo.md` |

### Add a rule

Create a type that follows ``ProjectRule``, write its tests, and add it to the list in ``CheckCommand``. A rule that is not in the list is reported as unused.

### Limits

- Swift code is read by a small parser of our own, because Apple's parser is a separate package. Code that it does not understand is reported, not skipped.
- Metal code is read by another one. It knows structures, enumerations, constants and functions. Macros, templates and conditions are reported, because they could hide other code.
- Unused code is found by name only. If two declarations share a name, use of one also protects the other. Classes that macOS creates are found in the app's `Info.plist`.
- Errors thrown when a property is read are not checked.
- Texts for the user are recognized by their form. In the interface, this is almost every literal with words. In other modules, it is every complete sentence, because they also hold names from cameras.
- Direct access to files, the internet and the time is found by the names of the usual types. Apple's own frameworks, such as AVFoundation, open files themselves.
- A Metal function that starts a stage, such as `fragment`, counts as used if its name stands alone in a text. That is how Swift asks for it.

**May import:** only Foundation.
