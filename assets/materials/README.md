# Third-party materials

## brickOrange/
- Source: https://github.com/Qwertygiy/godot-material-brick-orange
- Textures created by Soady: https://www.facebook.com/soady3D/posts/202166290116657
- License: Unlicense (public domain) — see `brickOrange/LICENSE`
- Used for: the dungeon wall material (`brickOrange/brick_orange.tres`)

The upstream repo targets Godot 3.1 and ships a `SpatialMaterial` in Godot 3
text format. `brick_orange.tres` is a hand-ported Godot 4 `StandardMaterial3D`
that keeps the original texture assignments:

- DIFF -> albedo
- SPEC -> metallic texture (alpha channel)
- DISP -> roughness texture (alpha channel)
- NORM -> normal map (rendered two-sided flip, `normal_scale = -1`)
- AO   -> AO texture (light affect 0.33)

Differences from upstream:

- World-space triplanar UV1 mapping (`uv1_scale = 0.5`, i.e. one tile per 2 m),
  because the dungeon walls are merged boxes of varying sizes — plain UVs would
  stretch the bricks differently on every merged run.
- The logo (`orange_brick_logo.png`) was not copied; it is only used by the
  upstream README.
- Texture import settings were regenerated for Godot 4 (normal map flagged as
  such, mipmaps enabled). Upstream `.import` files were not carried over.
