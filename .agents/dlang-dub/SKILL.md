---
name: dlang-dub
description: Build DLang packages, edit dub.json or dub.sdl, diagnose DMD or LDC import and linker errors, and run D unittests.
---

# DLang · DUB and Unit Tests

## Reproduce the failing target

1. Locate the package manifest and CI command. Record the working directory, DUB and compiler versions, architecture, configuration and build type. Inspect dub.selections.json before changing dependency versions.
2. Review project hooks before running unfamiliar code. Repeat the original command. For a default package, try `dub build` and `dub test`. Use `dub describe` for resolved settings and `dub test -v` for the compiler invocation.
3. Identify the failing stage.
   - Missing module → compare the module declaration, path case, importPaths and subpackage dependencies.
   - Undefined symbol → inspect sourceFiles, excludedSourceFiles, linked libraries, architecture and linkage. A .di declaration can satisfy an import while the linker still needs an implementation.
   - Test-only error → inspect version(unittest), custom main functions, test imports and the package's unittest configuration.
   - Release-only failure → look for side effects inside assertions and differences in version or debug branches.
4. Preserve the manifest format. Review changes to dependency selections and avoid upgrading unrelated packages.

## Confirm the fix

Repeat the failing target and the regression test. Distinguish compilation from execution in the report. The standalone example uses enforce for external input validation and tests both conversion and range errors.

Run [example.d](example.d) from this directory with `dmd -unittest -main -run example.d`.
