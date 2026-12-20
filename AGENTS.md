# AGENTS.md

## D development

- Build MeshTool with `betterC` to keep the binary small.
- Use descriptive names and focused functions to keep code readable.
- Never add comments to code files.

## Language

- Write all UI text in English.
- Translate non-English requests into English and reply in English.

## Requests

- Handle requests directly unless delegating feedback.
- When delegating feedback, use the existing context and send each task directly to the responsible subagent without re-exploring the project.
- Assign independent tasks in parallel to up to four subagents, avoid overlapping edits, and end the parent turn immediately after dispatch.
