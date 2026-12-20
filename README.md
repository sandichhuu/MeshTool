# MeshTool

MeshTool is a Windows command-line tool designed for AI agents. Describe the static 3D model you want, and your agent can create, edit, texture, and preview it, then export it as OBJ, GLB, or STL. Animation is unsupported.

![Airship model](assets/airship-sheet.png)

## Get started with your agent

1. **Download MeshTool.** Get `meshtool.exe` from the [latest GitHub release](https://github.com/sandichhuu/MeshTool/releases/latest) and save it in a permanent folder.
2. **Add the folder to PATH.** In Windows, open **Edit environment variables for your account**, select **Path**, then choose **Edit** and **New**. Add the folder containing `meshtool.exe` and save your changes.
3. **Install the skills.** Copy the contents of this repository's [skills folder](skills/) into your project's skills directory. For Codex, the preview skill should be at `.agents/skills/meshtool-preview/SKILL.md`.
4. **Prompt your agent.** Restart your agent so it picks up the updated PATH and skills. Open your project and describe what you want it to do.

### Example prompt

> Use MeshTool to create a low-poly treasure chest with a curved lid, dark wooden planks, and brass bands. Save the mesh in my project and open an interactive preview so I can review it before you export it as a GLB.

## Showcase

![Goblin model](assets/goblin-view.png)
![Island model](assets/island-view.png)
