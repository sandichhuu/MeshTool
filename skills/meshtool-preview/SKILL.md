---
name: meshtool-preview
description: Open a MeshTool .mesh project in the local interactive HTMLPreview viewer with an optional PNG texture and manage session shutdown. Use for 3D inspection, not static UV overlays.
---

# MeshTool HTMLPreview

Check `meshtool help preview` for support in the installed build. If unavailable, report that limitation.

Require a model path. Quote paths containing spaces. Choose one command according to the requested view.

```text
meshtool preview crate.mesh
meshtool preview crate.mesh --texture crate-color.png
```

Launch the command asynchronously and retain its process handle. Let MeshTool open the browser tab. Do not open a second viewer or keep a monitoring connection to the page. Report the local URL once ready. Explain that dragging orbits the camera and scrolling zooms.

Closing the last preview tab must stop the hosting process automatically. Allow three seconds for refresh or reconnection. If monitoring the session, verify process exit after the viewer disconnects. If shutdown fails after a confirmed close, stop only the process started for this session. Never stop unrelated MeshTool processes or restart a closed preview. When the user explicitly requests shutdown, interrupt the tracked host and verify it exits.
