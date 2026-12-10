# Game configuration schema

`configs/game.json` contains global project metadata, runtime limits, and feature switches used by managers. It must remain data only.

`max_levels` is `0` for the continuing campaign, which has no fixed final level. A positive value is an optional cap for a deliberately limited edition. When it is `0`, the game discovers the contiguous level files shipped in `levels/`; adding the next numbered file extends the same campaign and unlock path. The campaign is authored and expanded through content updates; `0` does not mean levels are procedurally generated at runtime.

`max_lives`, `max_moves`, and `minimum_match` are positive gameplay limits. `target_fps`, `target_physics_fps`, `save_version`, and `build_number` are non-negative integers. Feature switches are booleans.
