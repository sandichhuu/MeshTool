---
name: dlang-memory
description: Review DLang ownership, GC allocation, @safe, @trusted, @nogc, scope, return scope and resource cleanup.
---

# DLang · Memory and Lifetimes

## Trace ownership across the call boundary

- For every escaping slice, pointer or delegate, identify the backing storage, owner, expiry and retained references. Check captured locals, stack slices and pointers held across resize operations.
- Use scope for non-escaping borrows. For returned views, check return scope lifetime relationships under the project's compiler settings. When the result must outlive the source, copy it or accept caller-owned storage.
- Keep public operations @safe where possible. Limit @trusted to the smallest auditable operation. Explain how bounds, alignment and lifetime hold for every input reachable from safe code. Keep arbitrary caller callbacks outside that boundary.
- @nogc restricts GC allocations. For a zero-allocation requirement, also inspect malloc and external libraries. Check concatenation, closures, formatting and error paths. Compile the caller and callee with the promised attributes.
- Attach scope(exit) after successful acquisition. For ownership transfers, identify who releases the resource on every return and exception path.

## Check failure behavior

Test a short destination and verify whether it remains unchanged. The example writes a pair into caller-owned storage and checks both paths under @safe @nogc nothrow.

Run [example.d](example.d) from this directory with `dmd -unittest -main -run example.d`.
