# Session Mode

`meshtool session FILE.mesh [--json]` keeps one project in RAM and reads commands from stdin. The file is written to disk once, when the session ends.

## Lifecycle

1. Start: `meshtool session model.mesh`. The project is locked, loaded and validated once.
2. Type or pipe one command per line. Each reply is flushed immediately.
3. End with `exit`, `quit` or end of input. The mesh is validated and saved once, then the lock is released.

## Command lines

- Use the normal command syntax without the FILE argument: `add box --size 1,1,1`, `move --vertices 1,2 --by 0,1,0`, `extrude --face 3 --distance 0.5`.
- Quote values that contain spaces with double quotes.
- Blank lines are ignored.
- Each reply is the usual result. With `--json` it is one JSON object per line.

## Session commands

| Command | Effect |
| --- | --- |
| `save` | Write the project to disk now and stay in the session. |
| `undo` | Restore the state before the last successful edit. One level. |
| `discard` | End the session without saving. |
| `exit`, `quit` | Validate, save once and end the session. |

## Errors

- A failed command prints its error and leaves the in-RAM mesh unchanged. The session continues.
- `new`, `preview` and `session` are rejected with `SESSION_UNSUPPORTED`.
- If the final validation fails on `exit`, nothing is written and the session stays open.

## Saving rules

- End of input without `exit` saves.
- Ctrl+C discards and releases the lock.
- Edits never touch the disk between `save` calls.

## Exit status

`0` after a normal end, `2` for invalid arguments, `4` when the lock cannot be taken.
