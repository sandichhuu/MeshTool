# MeshTool

![](assets/airship-sheet.png)

MeshTool is a command-line tool for creating, editing, and texturing static 3D meshes. People, scripts, and AI agents can use the same workflow to build a model, generate a painting guide, inspect it in a browser, and export it as OBJ, GLB, or STL.

> **Static models only.** MeshTool does not support animation. This applies to editing, previewing, and exporting models in every format, including GLB.

## Build and run on Windows

Install DMD and the Microsoft C++ build tools. Run these PowerShell commands from the repository root.

```powershell
.\build.ps1
.\release\meshtool.exe --help
.\test\run.ps1
.\test\cli.ps1
```

The build uses `-betterC` and produces a standalone `release\meshtool.exe`. Add the release directory to PATH or use the full executable path in the examples. Each command reads or writes a versioned JSON project. Use `--force` to replace an existing output. Preview requires a WebGL 2 browser and runs a temporary loopback server.

## Try the chest

![Textured chest](examples/Preview.png)

```powershell
.\release\meshtool.exe validate examples\chest\Chest.mesh --textured
.\release\meshtool.exe preview examples\chest\Chest.mesh --texture examples\Chest.png
```

Keep the editable project beside its PNG. The [exported GLB](examples/Chest.glb) embeds the texture and can travel alone.

## Example workflow

### 1. Build a crate

Create a two-meter cube, inspect its faces, and raise the top by half a meter.

```powershell
meshtool new crate.mesh
meshtool add crate.mesh box --size 2,2,2
meshtool inspect crate.mesh --faces --json
meshtool move crate.mesh --faces 1 --by 0,0.5,0
meshtool validate crate.mesh
```

MeshTool uses a right-handed coordinate system with +Y up. On a fresh box, face 1 is the top. Moving it raises four shared vertices, stretching the side walls. For an existing model, use `inspect` to find the face IDs before editing.

### 2. Generate a painting guide

```powershell
meshtool uv unwrap crate.mesh --size 2048 --padding 16
meshtool uv template crate.mesh --out crate-uv.png
```

The unwrap maps each face to a region of the texture called a UV island. The template command produces two matching files.

- `crate-uv.png` is a transparent overlay showing the island outlines.
- `crate-uv.json` identifies each face and records its pixel coordinates, the project ID, and the layout revision.

In an image editor, lock the guide as the top layer and paint underneath it. Try painting wood planks across the crate with a shipping stamp centered on face 1. Extend the wood color 8 pixels beyond each outline to reduce visible seams.

Hide the guide and save the artwork as `crate-color.png`. Keep the canvas at 2048 × 2048 pixels and preserve each island's position and orientation.

### 3. Check the texture

```powershell
meshtool texture set crate.mesh --image crate-color.png --layout crate-uv.json
meshtool uv preview crate.mesh --out review.png
meshtool validate crate.mesh --textured
```

Open `review.png` to check that the stamp sits inside the top face. Validation can catch an outdated layout or incorrect image dimensions, but shifted artwork can still pass those checks.

```powershell
meshtool preview crate.mesh
meshtool preview crate.mesh --texture crate-color.png
```

Preview opens a browser tab with three display modes. **Wireframe** shows polygon edges in bright blue and triangulation diagonals in dimmer blue. **White** shows the shape with matte white shading. **Textured** uses the project's bound PNG or a session-only override supplied with `--texture`. The first command starts in White and the second starts in Textured. Without a PNG, the Textured button is disabled.

Switch modes without changing the camera. Drag to orbit, scroll to zoom, and select **Reset view** to frame the whole model again.

Close the last preview tab to stop the server. A three-second delay lets you refresh the page without ending the session.

### 4. Export the model

```powershell
meshtool export crate.mesh --out crate.glb --textured
meshtool export crate.mesh --out crate.obj --textured
meshtool export crate.mesh --out crate.stl
```

| Format | Output |
| --- | --- |
| GLB | A single glTF 2.0 binary with the texture embedded. |
| OBJ | An OBJ file with companion MTL and PNG files. Keep all three together. |
| STL | Binary triangle geometry without UVs or textures. Coordinates are in meters, but STL stores no unit metadata. |

For geometry-only OBJ or GLB export, skip texture binding and omit `--textured`. STL always exports geometry only and rejects `--textured`.

## Editing a textured mesh

Moving vertices preserves UV coordinates, so the artwork may stretch. Adding or removing faces invalidates the layout and clears the texture binding. Running `uv unwrap` also clears the binding and creates a new layout revision. Generate a fresh guide and bind the artwork again after changing the layout.

## Automation

Every command is designed to accept `--json` and return one JSON object on standard output. Diagnostics go to standard error. For example, an edit that refers to a missing face would return

```json
{"ok":false,"error":{"code":"UNKNOWN_FACE","ids":[37]}}
```

Failed edits leave the saved project intact. A script or agent can inspect the reported IDs, correct the selection, and retry just that step.

| Exit code | Meaning |
| --- | --- |
| 0 | Success |
| 2 | Invalid arguments |
| 3 | Invalid mesh or texture data |
| 4 | File error |

See the [command reference](DESIGN.md#command-contract) for more editing operations and the [acceptance checks](DESIGN.md#acceptance-checks) for expected behavior.
