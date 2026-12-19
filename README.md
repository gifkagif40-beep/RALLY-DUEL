# RALLY DUEL

Two-player winter rally prototype built with Godot 4.

## Current project

- Snow-covered forest rally stage with a winding road, snowbanks, tire marks, fir trees, and start/finish gates.
- Two driver paint slots: blue Subaru-style car and red Mitsubishi-style car.
- Third-person chase camera, mouse look, and first-person toggle with C.
- Cloudflare Worker room service with six-character invite codes and WebSocket state relay.

## Online play

Cloudflare multiplayer endpoint:

`https://rally-duel.gifkagif40.workers.dev`

- Health: `/health`
- Create room: `POST /api/rooms/create`
- Join room: `POST /api/rooms/join` with JSON `{"code":"ABC123"}`
- WebSocket: `wss://rally-duel.gifkagif40.workers.dev/ws?room=ABC123`

The room server supports two WebSocket drivers and relays car state packets. The current prototype still simulates vehicle physics locally in Godot; this is not authoritative server-side physics or anti-cheat.

## Controls

- W / S — accelerate / reverse
- A / D — steer
- Space — handbrake
- C — switch first-person / third-person camera
- Mouse — rotate camera
- Esc — release mouse

## Vehicle asset status

The current vehicle meshes are still procedural placeholders. Exact, production-quality GC8 and Evo VI models have not yet been imported. fal 3D generation was attempted, but the connected fal account has no remaining credits, so no model generation was accepted. The intended targets are a 1998 Subaru Impreza WRX STI GC8 and a Mitsubishi Lancer Evolution VI.

## Open in Godot

1. Install Godot 4.x.
2. Clone this repository.
3. Import the folder containing `project.godot`.
4. Run the main scene.

The project has not yet been launched and tested in the Godot editor in this environment. Treat this as an active prototype, not a verified release build.


## Automatic 3D vehicle generation

The repository includes a headless Blender pipeline. Run the **Generate rally vehicle models** workflow from the GitHub Actions tab (or push a change to `tools/generate_vehicles.py`). GitHub Actions installs Blender on its runner, generates the low-poly Evo VI Marlboro rally car and Subaru GC8, exports `art/vehicles/rally_duel_vehicles.glb`, and commits the asset.

The generated models are a first procedural art pass and still need visual inspection in Godot/Blender before being treated as final production assets.
