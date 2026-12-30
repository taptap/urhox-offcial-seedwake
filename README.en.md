# KEEP THE LIGHT · 守灯

[中文](README.md) · [Attribution](ATTRIBUTION.md) · In Chinese: [walkthrough](docs/walkthrough.md), [development notes](LOCAL-DEV.md), [how the assets are made](docs/production.md)

![The red sail waits beyond the broken bridge. The title screen is the live scene](docs/captures/title.en.jpg)

On the night of the spring tide, your father's red sail waits beyond the broken bridge. The tower always answers with three flashes. Tonight not one light burns in the strait. You are Xiaoman, and you have to find out why, then bring the boat home.

KEEP THE LIGHT is a complete game built to show what the [UrhoX engine](https://github.com/taptap/urhox-engine) can do. You ride, dive, shoot a bow, fight with a parasol blade, meet four mechanical beasts and light a hundred towers. All gameplay is written in Lua. The island, the plants, the machines, the sea, the film in the sunken hall and every sound come from scripts in this repository, so you can read them, change them and bake them again.

| | | |
|---|---|---|
| ![Grass on the lookout cape](docs/captures/cape.jpg) | ![Riding across the broken bridge](docs/captures/ride.jpg) | ![The kelp forest at the old station](docs/captures/reef.jpg) |
| ![The drowned lamp room](docs/captures/hall.jpg) | ![The iron crab in the foundry](docs/captures/crab.jpg) | ![A hundred lights and three boats home](docs/captures/home.jpg) |

## Run it

**You need** 64-bit Windows 10 or 11, Python 3.11 or later, and a UrhoX engine that you compile yourself. No Python packages are required and nothing has to be baked first.

| | Minimum | Recommended |
|---|---|---|
| Graphics card | Vulkan or Direct3D 11, 6 GB | RTX 3070, 8 GB |
| Processor, memory | 6 cores, 16 GB | 8 cores, 16 GB |
| Disk | About 0.7 GB for the repository, 20 MB for compiled shaders | Same |

The recommended machine is the one we measured on. The minimum is an estimate from video memory use, not a test on real hardware.

**Compile the engine.** Install Git LFS, Visual Studio 2022 and CMake, then:

```bat
git clone https://github.com/taptap/urhox-engine
cd urhox-engine\Platform\Windows
gen_vs.bat
cmake --build build --target UrhoXRuntime --config Release
```

The project is tested with engine commit `a6204602` (2026-12-30). Later commits usually work too.

**Start.** Put this repository next to `urhox-engine` and double-click [Play.cmd](Play.cmd). If the engine lives somewhere else, create `urhox.local.json` in the root of this repository:

```json
{ "engine": "C:/UrhoX/urhox-engine" }
```

The environment variable `URHOX_ENGINE` works as well. `.\Play.cmd --doctor` prints the engine and the resource folders that will be used. Without the launcher, run `UrhoXRuntime.exe main.lua -project=<this repository> -w`.

**Graphics API.** The launcher starts with Vulkan. Add `--renderer dx11` for Direct3D 11. Both draw the same picture. The first start compiles shaders behind a progress bar, and the window may stay in the background. On the recommended machine this takes about two minutes with Vulkan and twelve with Direct3D 11, where two large shaders hold the bar for three minutes each. The result is kept. Later starts take some twenty seconds.

The game follows the system language. You can switch between English and Chinese in the settings.

## Controls

Prompts show the keys of the device you used last. Keys can be changed in the settings.

| Action | Keyboard and mouse | Gamepad |
|---|---|---|
| Move, look | W A S D, mouse | Left stick, right stick |
| Walk | Hold V | Tilt the left stick a little |
| Jump, swim up | Space | A |
| Roll, sprint, dive | Tap Shift to roll, hold to sprint. Speeds up a ride, dives under water | B |
| Crouch, slide | C, slides while sprinting | D-pad ↓ |
| Mount, set the core, answer your father | E when close | X |
| Pine bow | 1. Right button aims, left button taps or draws | D-pad ←, LT aims, RT shoots |
| Parasol blade | 2. Left button strikes, cleaves in the air, right button guards | D-pad →, RT strikes, LT guards |
| Sheathe, draw | X | Y |
| Survey lamp, wakes flowers | F | LB |
| Track collectibles or songs | Q, again to stop | RB |
| Back to the checkpoint | R | D-pad ↑ |
| Journal, pause | Esc | Menu |
| Inspector, free camera | Tab, F9 | View, press the right stick |

The game saves at every checkpoint and with every find, and pauses when you switch to another window. The title screen continues a voyage or starts any of the six chapters. Saves and settings live in the user profile under `UrhoX/KeepTheLight`, not in the repository.

## Where to find the engine at work

![The inspector switched to the storm](docs/captures/inspector.en.jpg)

Press **Tab** at any time to open the inspector, or choose it on the title screen. It changes the time of day, the weather and each rendering feature live, and lets you turn the four machines around.

| Engine feature | In the game | Code |
|---|---|---|
| Deferred rendering, temporal cascaded shadows with a static cache, clustered light shadows | Everywhere, most lamps in the foundry and the lamp room | [engine.json](.project/engine.json), [Stage.lua](scripts/Game/Stage.lua) |
| SSGI, denoised SSR, GTAO, TAA, auto exposure, ACES | The bridge after the rain, the floor of the lamp room | [Quality.lua](scripts/Game/Quality.lua) |
| Volumetric clouds and their shadows, physical atmosphere, volumetric fog | Riding from dusk into the storm | [Weather.lua](scripts/Game/Weather.lua) |
| FFT ocean, underwater medium, buoyancy | The sea beyond the bridge, the stations below | [Tide.shader](assets/Shaders/BLGL/Tide.shader), [Swell.lua](scripts/Game/Swell.lua) |
| Custom shaders | 97 of them, 10 for compute. Skin, machines, plants, water, sky and light | [assets/Shaders/BLGL](assets/Shaders/BLGL) |
| Compute shaders | Coastal waves, ship wakes, caustics, the cached film | [SunsetSea.lua](scripts/Game/SunsetSea.lua), [PacketSea.lua](scripts/Game/PacketSea.lua) |
| Large terrain with holes, GPU grass, GPU instancing | Slopes and kelp forests, 72,000 instances of plants, fish and stones | [Orchard.lua](scripts/Game/Orchard.lua), [Meadow.lua](scripts/Game/Meadow.lua) |
| Animation state machine, IK, secondary motion | Walking, riding, diving and drawing the bow, the cape and the braid | [Pose.lua](scripts/Game/Pose.lua), [Neris.fsm](scripts/FSM/Neris.fsm) |
| Character controller, rigid bodies, navigation mesh | The gate breaks and floats, the crab circles the court | [Pilot.lua](scripts/Game/Pilot.lua), [Fracture.lua](scripts/Game/Fracture.lua) |
| Synthesised sound | 42 effects made from code, filtered under water and indoors | [Sound](scripts/Game/Sound) |
| Interface, gamepad, languages | Journal, inspector and settings in two languages | [Interface](scripts/Game/Interface), [Text](scripts/Game/Text) |

[LOCAL-DEV.md](LOCAL-DEV.md) (Chinese) covers where to start reading, the automatic playthroughs and the timing tools.

## Quality and frame rate

The settings offer high, medium and low. Medium is the default. Every effect runs at every level and the picture keeps its full resolution. The levels change how finely things are sampled, how detailed the plants are and how many lamps cast shadows, see [Quality.lua](scripts/Game/Quality.lua).

| | High | Medium | Low |
|---|---|---|---|
| Fog grid | 8 px, 128 slices | 16 px, 64 slices | 16 px, 64 slices |
| Light shaft samples under water | 56 | 32 | 20 |
| Cloud shadow map, same area of sky per texel | 384 | 224 | 160 |
| Global illumination, reflections | Level 2 | Level 1 | Level 1 |
| Lamps with shadows on screen | 8 | 8 | 2 |
| Shadows of kelp and corals from lamps | Yes | No | No |
| Smooth edges on swaying kelp and corals | Yes | Yes | No |
| Distance to simpler plants on land | 100% | 80% | 40% |
| Distance to simpler plants and fish in the sea | 100% | 60% | 40% |
| Reach of the grass | 100% | 100% | 76% |
| The film in the hall | 720p, 633 MB of video memory | Same | 360p, 83 MB |

Measured on an RTX 3070 with an i7-10700K at 1920×1080, Vulkan, interface on, no frame limit. An automatic playthrough takes the same route at every level, in turns, three to six times. These are averages, with the 95th percentile frame time in brackets.

| Frames per second | High | Medium | Low |
|---|---|---|---|
| From the cape to the leap into the sea | 53 (26 ms) | 61 (24 ms) | 63 (20 ms) |
| The three stations on the sea floor | 51 (25 ms) | 69 (20 ms) | 72 (19 ms) |

## License

The license of the code and the art is not decided yet. Please do not redistribute them until it is. Sources and terms of third-party assets are listed one by one in [ATTRIBUTION.md](ATTRIBUTION.md).

**The head of the heroine must not be redistributed.** The present head and its textures come from GymBundleBoysandGirls, `SK_GYMGIRLS_HEAD_02`, for personal study only. It is being replaced with one made for this project.
