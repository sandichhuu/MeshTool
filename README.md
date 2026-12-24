# MeshTool

MeshTool is a Windows command-line tool designed for AI agents. Describe the static 3D model you want, and your agent can create, edit, texture, and preview it, then export it as OBJ, GLB, or STL. Animation is unsupported.

![Airship model](assets/airship-sheet.png)

## Get started with your agent

1. **Download MeshTool.** Get `meshtool.exe` from the [latest GitHub release](https://github.com/sandichhuu/MeshTool/releases/latest) and save it in a permanent folder.
2. **Add the folder to PATH.** In Windows, open **Edit environment variables for your account**, select **Path**, then choose **Edit** and **New**. Add the folder containing `meshtool.exe` and save your changes.
3. **Install the skill.** Copy the entire [meshtool folder](skills/meshtool/) into your project's skills directory. For Codex, the file should be at `.agents/skills/meshtool/SKILL.md`.
4. **Prompt your agent.** Restart your agent so it picks up the updated PATH and skill. Open your project and describe what you want it to do.

### Example prompt (GPT6.3 Astra used on this example)

> A cute low-poly 3D goblin warrior, full body, standing and facing forward. Bright green skin, oversized pointed ears with warm coral inner ears, large expressive yellow eyes, thick dark-green eyebrows, wide nose, small tusks and a mischievous smile. Wearing a teal tunic, red scarf, dark belt with a golden buckle, purple trousers, wrist wraps and chunky brown boots. Holding a simple wooden spear with a pale blue stone tip. Small gold hoop earring. Faceted polygon shapes, clean geometric surfaces, vivid colors, soft studio lighting, centered character, plain dark navy background, toy-like fantasy game asset.

![Goblin model](assets/goblin-view.png)

>A floating voxel island in a cute Minecraft-inspired style, shown in isometric view. A small grassy landmass made of crisp cubic blocks, with layered brown dirt and dark gray stone underneath. On top, a blocky tree with a brown cube trunk and a chunky canopy of bright and dark green cubes. A narrow turquoise stream crosses the grass and spills over the island’s edge as a vertical waterfall, with a few tiny light-blue water droplets falling beside it. Scatter small red, yellow, and white cube flowers across the grass. Centered composition, clean geometric shapes, vivid colors, soft studio lighting, plain dark navy background, polished 3D game asset.

![Island model](assets/island-view.png)

## Star History

<a href="https://www.star-history.com/?repos=sandichhuu%2Fmeshtool&type=date&legend=top-left">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/chart?repos=sandichhuu/meshtool&type=date&theme=dark&legend=top-left" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/chart?repos=sandichhuu/meshtool&type=date&legend=top-left" />
   <img alt="Star History Chart" src="https://api.star-history.com/chart?repos=sandichhuu/meshtool&type=date&legend=top-left" />
 </picture>
</a>
