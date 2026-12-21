# The Tenth Seal

A co-op first-person adventure game set in an Indian world inspired by **Mohenjo-daro**.
Wash up on a strange coast with your crew, cross jungles, ember caves, a frozen mountain pass and a haunted
castle, solve puzzles, fight giant guardians and a dragon, and claim the ancient seals one by one.

Built in **Godot 4.7** (GDScript). Runs on **Windows** and **Android**, with **online co-op for up to 7 players**
and built-in voice chat.

![The castle courtyard under the blood moon](docs/screenshots/courtyard.jpg)

| | |
|---|---|
| ![Vritra on the Dragon's Roost](docs/screenshots/dragon-roost.jpg) | ![Vritra, the drought dragon](docs/screenshots/vritra.jpg) |
| ![The Hall of Dancing Skeletons](docs/screenshots/skeleton-hall.jpg) | ![By torchlight](docs/screenshots/torchlight.jpg) |

## Play it

Download the latest build from the **[Releases](../../releases)** page:

- **Windows:** download `TheTenthSeal-Windows-Game.zip`, unzip it, run `TheTenthSeal.exe`.
  If Windows Firewall asks, click **Allow** (needed for multiplayer).
- **Android:** download `TheTenthSeal-Android.apk` on your phone, open it and allow "install unknown apps".
  Android 7+ (64-bit). Graphics start on Low; touch controls are on screen.

`HOW-TO-PLAY.txt` inside the Windows zip has the short version of everything below.

## The journey

| Chapter | Where | What waits there |
|---|---|---|
| 1 | **Salt Landing** | The shore, the first shrines, bandits and a stone Guardian |
| 2 | **The Whispering Jungle** | A long winding path, tigers, a lion, wolf packs and the wind-throwing Storm Guardian |
| 3 | **The Ember Caves** | Torchlit tunnels, a raider camp, magma hounds, a lava hall and the Fire Guardian |
| 4 | **The Frozen Pass** | A snowstorm, parkour paths and a two-headed Ice Giant that never gives up the chase |
| 5 | **The Giggling Castle** | A haunted fort of co-op puzzle rooms, the invisible Phantom, the lost Talwar and **Vritra the dragon** |
| 6 | **City of the Seal-Makers** | The river valley and the last seals |

## Features

- **Online co-op for up to 7 players.** The host's machine runs the world; everyone else joins by address.
  Phones and computers play together.
- **Voice chat** (press V), positional, so crewmates nearby sound louder. Text chat and chat commands too.
- **Co-op puzzle rooms** that need two people: a pressure plate and a gate, a lantern that reveals a hidden
  floor, levers that must be pulled together. Playing alone, a friendly ghost called Boo takes the second role.
- **Boss fights** with their own mechanics: a ghost you can only hurt when your light finds it, a dragon only
  the legendary Talwar can cut, giants that throw wind, fire and ice.
- **Seven traveller classes** (Scout, Climber, Medic, Mechanic, Historian, Forager, Quartermaster),
  each with its own ability.
- **Survival:** health, food, water, bandages, timber and crafting, a day/night cycle, loot from chests and enemies.
- **Difficulty:** Easy, Medium, Hard, Hardcore, or **Peaceful** (no enemies, just explore). The host can
  change it in-game.
- **Sound** made in code: generated sound effects, synthesised creature voices for every giant, and a full
  volume mixer.

## Controls (keyboard and mouse)

| Key | Action |
|---|---|
| **WASD**, Shift, Space | Move, sprint, jump |
| Mouse | Look, left click to attack or shoot |
| **1–8** / mouse wheel | Weapons: pistol, knife, axe, then shotgun, rifles and the Talwar once unlocked |
| **E** | Use: seals, signs, chests, gates, levers |
| **R** | Your class skill |
| **T** | Torch on/off |
| **H** / **X** | Bandage / flare |
| **F** / **G** | Eat / drink |
| **M** | Map |
| **B** | Backpack |
| **V** | Voice chat on/off |
| **Enter** | Text chat (`/help` lists commands) |
| **Tab** (hold) | Crew stats |
| **Esc** | Menu: difficulty, sound volumes, graphics, controls |

## Playing together

One player presses **Host an expedition**; the others type the host's address and press **Join**.
The game uses **UDP port 24565**.

- **Same Wi-Fi:** use the local address shown on the host's title screen (e.g. `192.168.1.12`).
  Some campus Wi-Fi blocks this; a phone hotspot or one of the options below works instead.
- **Over the internet:** the easiest way is [Tailscale](https://tailscale.com) (free): everyone joins the
  host's Tailscale network and uses the host's `100.x.y.z` address. ZeroTier, playit.gg (UDP tunnel to
  port 24565) or router port-forwarding also work.

## Open the project in Godot

1. Install **Godot 4.7.2 (Standard, not .NET)** from <https://godotengine.org/download>.
2. Clone or download this repository.
3. In Godot: **Import** → choose `project.godot` → **Import & Edit**. The first import takes a few minutes.
4. Press **F5** to play.

To export your own builds: **Editor → Manage Export Templates → Download and Install**, then
**Project → Export**. Android exports also need a JDK, the Android SDK and your own signing keystore
(the original signing key is not in this repository).

The longer development guide is in [`docs/GUIDE.md`](docs/GUIDE.md).

## Project layout

```
scenes/main.tscn        entry point
scripts/main.gd         title screen, hosting and joining
scripts/net.gd          networking; the host is the referee for state, damage and puzzles
scripts/island.gd       world layout, chapters, creatures and their stats
scripts/world.gd        builds the world: terrain, sea, sky, lighting, zones
scripts/player.gd       first-person controller, weapons, interaction
scripts/creatures.gd    animals, bandits and bosses: AI (run by the host) and sync
scripts/castle.gd       Chapter 5: the castle, its puzzles and the Dragon's Roost
scripts/dragon.gd       Vritra the dragon, built and animated in code
scripts/hud.gd          HUD, menus, map, chapter goals
scripts/synth.gd        generated sound effects and the audio mixer
tools/make_sfx.py       synthesises the creature voices into assets/sfx
assets/                 models, textures, music and sounds (see CREDITS.md)
```

## Credits

Third-party models, textures and the Godot Engine are credited in [CREDITS.md](CREDITS.md), with their
licences. Some models are CC-BY-4.0 and need their credit lines kept if you share the game.

## Licence

Copyright © 2026 Devansh. **All rights reserved.** See [LICENSE](LICENSE).
You may view the code and play the game; please don't copy, modify or redistribute it without permission.
