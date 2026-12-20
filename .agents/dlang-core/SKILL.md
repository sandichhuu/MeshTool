---
name: dlang-core
description: Write or review D language modules, structs, slices, associative arrays and Unicode text handling in .d files.
---

# DLang · Types and APIs

## Establish the API contract

- Match the module declaration to the path relative to the import root. Use selective imports to resolve overload conflicts. Use public import only for intentional re-exports.
- Check how callers copy the type. Structs have value semantics, but copying a struct containing a slice can still share the backing array. Class variables hold references. Inspect T.init before assuming zero initialization, especially for floating-point fields that default to NaN.
- Passing a dynamic array by value copies its pointer and length. Element writes can affect the caller. Rebinding the parameter only changes the local slice. Use ref when the caller's variable must be rebound. Appending can reallocate. Use .dup before destructive operations if a shallow copy suffices.
- For associative arrays, use `if (auto p = key in table)` and read `*p` to distinguish a missing key from a stored default value.
- A string is immutable(char)[]. Its length counts UTF-8 code units. Iterate with `foreach (dchar c; text)` for code points. For user-visible characters, test combining marks and joined emoji and use grapheme segmentation.

## Check the contract

Test empty input, duplicates and aliased storage. The example sorts a copy and verifies that the original order survives.

Run [example.d](example.d) from this directory with `dmd -unittest -main -run example.d`.
