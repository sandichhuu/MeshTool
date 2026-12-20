---
name: dlang-concurrency
description: Write or debug multithreaded DLang code using std.concurrency, spawn, send, receive, shared and thread-local storage.
---

# DLang · Concurrency

## Map state and messages to threads

- Mutable module variables normally use thread-local storage. Check whether threads are reading separate copies. __gshared bypasses shared type checking and supplies no synchronization.
- Prefer independent values or immutable data in messages. Inspect reference fields inside structs. Pass the destination Tid explicitly when workers spawn other workers.
- Match message tuple types and order to receive handlers. Add request IDs for concurrent outstanding work. Define how errors, shutdown and owner termination are handled.
- For shared state, identify the lock protecting the entire invariant. Separate reads and writes do not make an atomic update. Avoid waiting for messages or invoking unknown callbacks while holding a lock.

## Check progress and shutdown

Use receiveTimeout to bound the test's wait. A timeout leaves the worker running if it has not exited. For a looping worker, test a stop message and an exit acknowledgement separately. Avoid sleeps as a substitute for synchronization. The example uses a single request and a one-shot worker.

Run [example.d](example.d) from this directory with `dmd -unittest -main -run example.d`.
