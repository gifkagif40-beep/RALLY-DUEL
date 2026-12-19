# RALLY DUEL

A small 3D rally prototype built with **Godot 4**.

## Current prototype
- Forest rally stage with a winding road, roadside barriers and simple trees.
- Two placeholder rally cars: blue Subaru-inspired car and red Lancer-inspired car.
- Arcade driving, steering, braking and handbrake.
- Third-person chase camera, mouse orbit and first-person camera toggle.
- ENet multiplayer foundation for two players.

## Controls
- **W / S** — throttle / reverse
- **A / D** — steer
- **Space** — handbrake
- **C** — switch first-person / third-person
- **Mouse** — rotate camera
- **Esc** — release mouse; click the game window to capture it again

## Run
Open this folder in Godot 4.x and press Play.

## Multiplayer note
The current online prototype uses ENet direct connection on UDP port **24567**. The host must allow/forward that UDP port through their firewall/router and share their reachable public IP. This is not yet a room-code matchmaking service; reliable room codes need a publicly hosted relay/signaling service. LAN testing can use the host's local network IP.

## Next development steps
1. Replace procedural placeholder cars with licensed/owned detailed 3D assets.
2. Improve suspension, tire grip, weight transfer and drift model.
3. Build a more polished forest rally route with terrain elevation and checkpoints.
4. Add a hosted room-code service / relay for easy internet matchmaking.
5. Export Windows builds and test multiplayer latency.
