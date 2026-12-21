---
name: meshtool
description: Use the globally installed MeshTool CLI to create static 3D models from descriptions, edit .mesh geometry, inspect IDs, prepare UV layouts, bind PNG textures, preview models in an interactive 3D browser viewer, manage preview sessions, validate models, and export OBJ, GLB, or STL.
---

# MeshTool

Run `meshtool --help` from the user's project. MeshTool is installed globally on PATH. No source checkout or build is needed. If the shell cannot find it, check `Get-Command meshtool` on Windows and report a missing PATH entry if unresolved. Follow the installed help if versions differ. Running `meshtool` or `meshtool help` also prints usage.

## Required creation workflow

For each request to create or edit a model:

1. Create a Python script in the project for the requested model. Put the MeshTool CLI commands that build or edit the model in this script, and have Python run them in sequence. Check each command's exit status and stop if a command fails.
2. Choose geometry that matches the requested shape and style. Do not use basic primitives to approximate forms that need to look soft, organic, or specific to a requested style. Build suitable custom geometry instead. Use primitives only when they accurately fit the requested design.
3. Run the Python script to create or edit the model. Finish and validate the geometry, then generate its UV layout and template.
4. Use the image generation tool to create a texture image that fits the model and its UV layout. Use the UV template as a guide so the texture aligns with the islands. Bind the generated image to the model and review the UV result.
5. Only after the texture is ready and bound, launch the interactive web preview with the textured model.

## Command reference

Replace placeholders with actual values. Brackets mark optional arguments and pipes separate alternatives. Quote paths with spaces and comma-separated values in PowerShell, for example `--by "0,1,0"`. Append `--json` for structured results. Check the exit status before continuing. Use `--force` only for intended replacements.

```text
meshtool new FILE.mesh [--force]
meshtool add FILE.mesh box --size X,Y,Z [--at X,Y,Z]
meshtool add FILE.mesh cylinder --radius R --height H [--segments N] [--at X,Y,Z]
meshtool vertex add FILE.mesh --at X,Y,Z
meshtool face add FILE.mesh --vertices IDS
meshtool inspect FILE.mesh [--vertices] [--faces]
meshtool move FILE.mesh SELECTION --by X,Y,Z
meshtool rotate FILE.mesh SELECTION --axis x|y|z --degrees D [--pivot X,Y,Z]
meshtool scale FILE.mesh SELECTION --factor X,Y,Z [--pivot X,Y,Z]
meshtool extrude FILE.mesh --face ID --distance D
meshtool delete FILE.mesh --faces IDS | --vertices IDS
meshtool validate FILE.mesh [--textured]
meshtool uv unwrap FILE.mesh [--size 2048] [--padding 16]
meshtool uv template FILE.mesh --out guide.png
meshtool texture set FILE.mesh --image color.png --layout guide.json
meshtool uv preview FILE.mesh --out review.png
meshtool export FILE.mesh --out FILE.obj|FILE.glb|FILE.stl [--textured]
meshtool preview FILE.mesh [--texture color.png]
```

## Modeling

- Create a project with `new` or inspect an existing one. Edits update the file in place. Run them sequentially. Keep the editable project alongside the requested exports.
- Use boxes and Y-axis cylinders for simple parts. Centers and transform pivots default to the origin. Cylinders default to 24 segments. Supply a pivot explicitly to rotate a part around its own center.
- For custom geometry, add vertices first and pass their IDs in perimeter order to `face add`. Get current IDs with `inspect FILE.mesh --vertices --faces --json`. Reinspect after topology changes.
- Replace SELECTION with exactly one of `--all`, `--vertices IDS`, or `--faces IDS`. IDS is a comma-separated list. Face transforms move shared vertices too. Extrude takes one face ID. Delete accepts a face or vertex list.
- Validate before export.

## Texturing and delivery

1. Finish geometry, then run `uv unwrap` and `uv template`. The template produces a PNG guide and matching JSON layout.
2. Use the image generation tool with the UV template as a guide to create a separate color PNG at the guide dimensions. Bind it with `texture set` using the matching JSON. Keep the PNG accessible to the project. On STALE_LAYOUT, regenerate the guide for the current layout and create or align the texture for the updated layout before rebinding.
3. Use `uv preview` for a flat review PNG. Use `meshtool preview FILE.mesh --texture color.png` to try a PNG in 3D without rebinding.
4. For textured delivery, run `validate` and `export` with `--textured`. Choose GLB or OBJ and keep any material and image sidecars together. STL supports geometry only.

## Interactive 3D preview

Check that the installed help lists preview before launching. Require a model path. Quote paths containing spaces. Choose one command according to the requested view.

```text
meshtool preview crate.mesh
meshtool preview crate.mesh --texture crate-color.png
```

Launch the command asynchronously and retain its process handle. Let MeshTool open the browser tab. Do not open a second viewer or keep a monitoring connection to the page. Report the local URL once ready. Explain that dragging orbits the camera and scrolling zooms.

Closing the last preview tab must stop the hosting process automatically. Allow three seconds for refresh or reconnection. If monitoring the session, verify process exit after the viewer disconnects. If shutdown fails after a confirmed close, stop only the process started for this session. Never stop unrelated MeshTool processes or restart a closed preview. When the user explicitly requests shutdown, interrupt the tracked host and verify it exits.
