# Instructions for Codex

- Keep the model and reasoning effort selected by the user. Do not lower them to save usage.
- Work on the specific requested task. Inspect only the files needed to understand and change it; avoid broad repository scans and rereading unchanged files.
- Make the smallest change that solves the task. Do not redesign or rewrite unrelated systems.
- Validate proportionally to the change. For a GDScript or Godot project change, run one Godot headless project load after editing. Do not repeat a successful check unless a later edit could affect it or the user asks.
- Do not run full test suites, builds, exports, benchmarks, or multiple redundant checks unless the task needs them or the user requests them.
- If a check fails, report the first relevant error and fix that before running the check again. Do not keep retrying unchanged commands.
- Keep progress and final reports concise: state what changed and the single validation result.
- Use Blender or Godot only when the task needs them. Prefer direct edits to the relevant project files for simple changes.
