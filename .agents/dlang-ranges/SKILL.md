---
name: dlang-ranges
description: Build or optimize DLang pipelines and custom ranges using std.algorithm, std.range, UFCS and lazy evaluation.
---

# DLang · Ranges and Phobos

## Require only the capabilities the algorithm uses

- Use isInputRange for empty, front and popFront. For an independent second traversal, require a forward range and take .save before consuming it. Check hasLength separately when the algorithm needs a length.
- map and filter defer work. Avoid depending on predicate call counts. Keep the source alive through consumption. If the source reuses a buffer, copy retained elements before popFront.
- Bound an infinite source before collecting it. `take(n).filter!pred` searches the first n elements. `filter!pred.take(n)` searches for n matches and can wait forever.
- Materialize with .array when a caller needs stored results, random access or a separate evaluation phase. Check the element type for UTF-8 strings because front can decode to dchar.

## Check consumption

Use a lazy source and a finite input with no matches. For a custom range, assert the promised traits at compile time and test that advancing a saved forward range leaves the original position intact. The example bounds an infinite sequence of matches.

Run [example.d](example.d) from this directory with `dmd -unittest -main -run example.d`.
