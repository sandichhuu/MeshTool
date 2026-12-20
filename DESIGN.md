# MeshTool design

MeshTool is a proposed command-line tool for creating, editing, and texturing meshes. An AI agent can use it through a SKILL that teaches the agent which commands to run and how to interpret their results. The same commands work for a person in CMD, PowerShell, or another terminal.

## Runtime

Ship a single executable written in D and built with `-betterC`. Implement mesh operations, UV layout, image handling, and export directly in the executable. Use the C runtime and operating system for basic services such as memory and file access. Require no third-party libraries, modeling application, graphics context, or running server.

Each invocation performs one operation and exits. Only HTMLPreview stays alive while its browser tab is open. The CLI has no interactive prompt or hidden selection state. The project file carries state between commands. An external image editor or image generation tool handles painting.

## First run

Create a crate, raise its top, and generate a texture guide. These examples use syntax shared by CMD and PowerShell.

```text
meshtool new crate.mesh
meshtool add crate.mesh box --size 2,2,2
meshtool inspect crate.mesh --faces --json
meshtool move crate.mesh --faces 1 --by 0,0.5,0
meshtool validate crate.mesh
meshtool uv unwrap crate.mesh --size 2048 --padding 16
meshtool uv template crate.mesh --out crate-uv.png
```

On a fresh box, face 1 is the top (+Y). Moving it raises the four shared vertices, stretching the side walls. After painting over the guide and saving the artwork as `crate-color.png`, continue with the same project.

```text
meshtool texture set crate.mesh --image crate-color.png --layout crate-uv.json
meshtool validate crate.mesh --textured
meshtool export crate.mesh --out crate.obj
meshtool export crate.mesh --out crate.glb
meshtool export crate.mesh --out crate.stl
meshtool preview crate.mesh --texture crate-color.png
```

## Command contract

Use `meshtool help` to list commands and `meshtool help <command>` for arguments, defaults, and examples. Coordinates use meters, a right-handed system, and +Y up. Angles use degrees. Lists are comma-separated without spaces. Quote paths containing spaces.

The examples below are independent. An agent should read IDs from command results before editing an existing project.

| Command | Effect |
| --- | --- |
| `new model.mesh` | Create an empty project. |
| `add model.mesh box --size 2,1,3 --at 0,0,0` | Create a box centered at the given point. The default center is the origin. |
| `add model.mesh cylinder --radius 1 --height 2 --segments 24` | Create a capped cylinder along Y. |
| `vertex add model.mesh --at 1,0,0` | Append a vertex and return its ID. |
| `face add model.mesh --vertices 1,2,3,4` | Join existing vertices in counterclockwise order as seen from outside. |
| `inspect model.mesh` | Report counts, bounds, UV status, and texture status. |
| `inspect model.mesh --vertices --faces` | Include vertex positions and each face's ordered vertex IDs, center, and normal. |
| `move model.mesh --vertices 2,3 --by 0,1,0` | Translate the selected vertices. |
| `rotate model.mesh --all --axis y --degrees 90 --pivot 0,0,0` | Rotate around the specified pivot. |
| `scale model.mesh --faces 1,2 --factor 1,2,1 --pivot 0,0,0` | Scale along the world axes. |
| `extrude model.mesh --face 3 --distance 0.2` | Replace one face with an offset cap and connecting sides along its normal. |
| `delete model.mesh --faces 4,5` | Remove faces and retain vertices for reuse. |
| `delete model.mesh --vertices 7,8` | Remove unused vertices. Reject vertices still referenced by faces. |
| `validate model.mesh --textured` | Check geometry, UVs, and texture binding. Omit the flag for geometry alone. |

Transforms require exactly one of `--vertices`, `--faces`, or `--all`. A face selection expands to unique vertex IDs. Each shared vertex moves once, including where it belongs to an unselected neighbor.

### Project and automation

Store one mesh in a versioned UTF-8 JSON file with the extension `.mesh`. Keep vertex positions, face loops, next-ID counters, UVs per face corner, layout revision, and an optional relative path to a base-color PNG. Per-corner UVs let adjacent faces share a position while using different pixels at a seam. Vertex and face IDs start at 1 in separate namespaces. Never reuse deleted IDs.

Path rules: a texture binding keeps a relative path only within the same drive and share; across drives or shares it stores the absolute path and reports that the binding is absolute. `dirName` returns a join prefix without a trailing separator, so callers join with an explicit separator, and `normalizePath` keeps drive-relative paths like `C:file` drive-relative. File operations reject paths that contain embedded NUL bytes.

Validate an edit in memory before replacing the project through a temporary file. Failed edits leave the previous project intact. Refuse to overwrite existing generated files unless the caller passes `--force`. Serialize writes to the same project.

Every command accepts `--json`. Emit one JSON object on stdout in this mode. Reserve stderr for diagnostics. For example, a successful vertex creation returns

```json
{"ok":true,"created":{"vertices":[9],"faces":[]},"uvStatus":"missing"}
```

A failed edit identifies the offending element so the agent can inspect and retry.

```json
{"ok":false,"error":{"code":"UNKNOWN_FACE","ids":[37]}}
```

Exit with 0 on success, 2 for invalid arguments, 3 for invalid mesh or texture data, and 4 for file errors. The SKILL should stop on failure, inspect the reported problem, and retry only the failed step.

## UV-guided painting

The saved UV coordinates determine where the model samples the image. Generate the guide from those exact coordinates and reuse them at export. Never infer UVs from the painted image.

1. **Unwrap.** Run `uv unwrap model.mesh --size 2048 --padding 16`. For the first version, project each planar face onto its own local plane. Pack the resulting islands at a common scale with at least 16 pixels between islands and around the atlas border. Use stable face IDs to break packing ties. Reject layouts that cannot fit without overlap or collapsed faces.
2. **Generate the guide.** Run `uv template model.mesh --out guide.png`. Write a transparent square PNG with island outlines and a matching `guide.json`. Record the project ID, layout revision, image dimensions, padding, and each face's ID, normal, and ordered pixel coordinates in the JSON. The image origin is top left, with X increasing right and Y increasing down. Keep labels in the JSON so they cannot appear in the texture.
3. **Paint in place.** Give the AI the guide image and face assignments from the JSON. Keep the guide locked as an overlay and paint on a separate layer underneath. Preserve the canvas dimensions, orientation, and island positions. Extend colors halfway into the padding to reduce seam artifacts. Hide the guide before saving an opaque RGB or RGBA PNG. If the image tool flattens layers, use the guide as a reference and check the output for baked-in outlines.
4. **Bind and review.** Run `texture set model.mesh --image color.png --layout guide.json`. Reject mismatched dimensions, project IDs, or layout revisions. Run `uv preview model.mesh --out review.png` to overlay the current outlines on a copy of the artwork. Have the agent inspect landmark placement and seams before export. If details drifted, repaint against the same guide. Matching dimensions alone cannot detect shifted artwork.
5. **Keep the layout stable.** Position edits preserve corner UVs and may stretch the artwork. Adding or removing faces invalidates the layout and clears the texture binding. Running unwrap again creates a new revision and clears the binding. Keep previous image files intact. Require a fresh guide and binding for the new revision.

Example painting instruction for the crate

> Use the supplied 2048 × 2048 guide as a fixed overlay. Paint wood planks inside each island. Put a shipping stamp in the center of face 1 and keep it clear of the edges. Extend the wood color 8 pixels beyond each outline. Preserve every island's position and orientation. Return only the painted canvas, without guide lines, labels, cropping, or resizing.

## Validation and export

Reject non-finite coordinates, broken references, repeated corners, zero-area faces, self-intersections, non-planar polygons, inconsistent winding across shared edges, and non-manifold edges. Report open boundaries and unused vertices as warnings so a plane can be exported. Textured validation also checks UV coverage for every corner, atlas bounds, overlapping island interiors, and the bound image against its layout.

Infer the format from `export model.mesh --out <path>`. Validate before writing. Allow geometry-only export when no texture is bound. Use `--textured` on export to require a valid texture. For OBJ and GLB, a missing bound file is an error. Triangulate polygons on an export copy, preserving winding and corner UVs. Generate flat face normals. Leave the editable project unchanged.

| Format | Output |
| --- | --- |
| OBJ | Write positions, normals, available UVs, and indexed triangles. For textured output, also write a sibling MTL and base-color PNG with relative references. Convert top-origin V to `1 - V` for bottom-origin OBJ readers. |
| GLB | Write a single glTF 2.0 binary with indexed triangles. Split vertices where normals or UVs differ. Keep top-origin UVs and embed the bound PNG as the material's base-color texture. |
| STL | Write binary STL with one normal and three positions per triangle. Preserve numeric coordinates in meters. STL has no unit metadata, UVs, or textures. Ignore texture bindings for this format and reject `--textured` before writing. |

## HTMLPreview

Use `preview` for interactive 3D inspection. The separate `uv preview` command still writes a 2D overlay.

```text
meshtool preview crate.mesh
meshtool preview crate.mesh --texture crate-color.png
```

Require a model path. Show the geometry with neutral shading when no image is supplied, even if the project has a bound texture. With `--texture`, validate the PNG dimensions and saved UV layout before starting the host. Apply the image only for this session. Leave the project and its texture binding unchanged.

Start a temporary HTTP server on an available loopback port and open the session URL in the default browser. Serve only the embedded viewer and the requested model and image data. Frame the whole model initially. Drag to orbit the camera around the center of the model bounds, scroll to zoom, and use **Reset view** to restore the initial framing.

Keep a connection open between the page and its host. When the last viewer disconnects, wait three seconds for a refresh to reconnect, then close the listener and exit the hosting process. Switching tabs or minimizing the browser must keep the session alive. Exit on browser launch failure, a 30-second initial connection timeout, or Ctrl+C. Print the session URL at startup, using a single JSON object in `--json` mode.

The [MeshTool skill](skills/meshtool/SKILL.md#interactive-3d-preview) describes how an agent should launch and clean up a preview session.

## Acceptance checks

- Run the crate workflow in CMD and PowerShell on a machine with only MeshTool installed, using a prepared PNG for the painting step.
- Open the binary STL in a viewer and compare triangle count, winding, and numeric bounds with the triangulated crate. Verify that `--textured` fails without writing an STL.
- Try both preview commands. Check shading, stamp placement, orbit, zoom, and reset. Verify that the project stays unchanged and missing model arguments fail before a server starts.
- Switch tabs and refresh the preview. Confirm it stays available. Close the last preview tab and verify that the host exits and releases its port after the reconnect window.
- Build a triangle from three vertex commands and one face command. Verify that deleting a referenced vertex fails without changing the project.
- Generate a guide twice from the same layout and compare the pixel coordinates. Edit a face's position and confirm its UVs stay fixed. Extrude it and confirm the old guide is rejected.
- Paint different colors in the four corners of an island and add an asymmetric arrow. Open the OBJ and GLB exports in compatible viewers and verify the same face, orientation, and corner colors. Move the GLB alone and the OBJ with its companion files to a new directory and verify that both still load their textures.
