---
name: dlang-templates
description: Design DLang generic APIs or debug template constraints, static if, mixins, __traits and compile-time function evaluation.
---

# DLang · Templates and CTFE

## Separate overload selection from instantiation

1. Reduce the failure to a call with concrete types. Temporarily print T.stringof and typeof(expr).stringof with pragma(msg, ...). Trace the first diagnostic through the instantiation chain. Remove debugging output afterward.
2. Express overload eligibility in a template constraint. Use std.traits for type properties or __traits(compiles, expression) for a required operation. Check whether two viable overloads are ambiguous.
3. Use static if when the discarded branch would be invalid for this type. Test alias parameters with both functions and lambdas when supported. Prefer typed templates when string mixins would obscure diagnostics.
4. Force CTFE with enum or static assert. Separate runtime state and I/O from the computation. For repeatedly referenced array literals, consider immutable storage to avoid repeated materialization.

## Check both sides of the constraint

Pair a negative compilation check with a valid call so a misspelled symbol cannot make the negative test pass unnoticed. Verify runtime behavior as well. The example accepts integers and rejects floating-point arguments.

Run [example.d](example.d) from this directory with `dmd -unittest -main -run example.d`.
