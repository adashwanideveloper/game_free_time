<p align="center"><img src="docs/screenshots/01-title.webp" alt="Hunted: 24 Hours title screen" width="100%"></p>

<h1 align="center">HUNTED: 24 HOURS</h1>

<p align="center"><b>Stay alive and the money is yours. Every hour, they are told exactly where you are.</b></p>

<p align="center">
<a href="https://github.com/adashwanideveloper/game_free_time/releases/latest/download/Hunted24.apk"><img src="https://img.shields.io/badge/Android-Install%20APK-ff4632?style=for-the-badge&logo=android&logoColor=white" alt="Install APK"></a>
<a href="https://github.com/adashwanideveloper/game_free_time/actions/workflows/build.yml"><img src="https://img.shields.io/github/actions/workflow/status/adashwanideveloper/game_free_time/build.yml?branch=main&style=for-the-badge&label=build" alt="Build status"></a>
</p>

## The story

You are out of money and out of time. A stranger offers a contract: a red tracker is locked to your wrist, the
streets are emptied, and a team of hunters is paid to catch you. Every hour you last pays more than the one before.
Last the whole contract and it is over: they go home and you go home rich.

There is one catch. **On every hour, the tracker tells all of them exactly where you are.**

## Screenshots

All taken in the game itself.

| | |
| --- | --- |
| ![The chase](docs/screenshots/04-chase.webp) **Run.** Two hunters behind you in the rain. | ![The fight](docs/screenshots/05-fight.webp) **Fight.** When there is no way out. |
| ![Shop](docs/screenshots/20-shop.webp) **Go inside.** In by the alley, out by the street. | ![Parking garage](docs/screenshots/22-garage.webp) **Hide.** Vans, lockers and bins. |
| ![The reveal](docs/screenshots/06-reveal.webp) **The reveal.** Every hour, they know. | ![Diner](docs/screenshots/21-diner.webp) **Diners.** Booths to duck behind. |
| ![Fog](docs/screenshots/23-fog.webp) **Fog.** They cannot see far. Nor can you. | ![Storm](docs/screenshots/24-storm.webp) **Storms.** Thunder covers your steps. |
| ![The alley](docs/screenshots/03-alley.webp) **Alleys.** Stay low and out of the light. | ![Day](docs/screenshots/08-day.webp) **Day.** Nowhere to hide in the open. |
| ![Night street](docs/screenshots/02-street.webp) **Night.** Street lamps and lit windows. | ![Contracts](docs/screenshots/10-contracts.webp) **Contracts.** 6, 12 or 24 hours. |

## Install on Android

1. On your phone, open **[Hunted24.apk](https://github.com/adashwanideveloper/game_free_time/releases/latest/download/Hunted24.apk)**. GitHub builds it automatically from the `main` branch.
2. Open the downloaded file and allow installing from your browser when Android asks.
3. Later versions install from inside the game: **Check for updates** on the title screen.

All builds are on the [releases page](https://github.com/adashwanideveloper/game_free_time/releases).

## How to play

One hour of the hunt is one minute of play.

| Control | What it does |
| --- | --- |
| Left thumb | Move. Push past the ring to sprint, which costs stamina |
| Drag elsewhere | Look around |
| Fist | Punch. Three in a row; the third one staggers |
| Roll arrow | Roll. Punches miss you while you roll |
| Crouching figure | Sneak. Silent, and harder to see |
| Double arrow | Jump |
| Hand | Hide in a bin, van or locker, or use first aid |

- **The map** shows buildings you can enter in gold, hiding places in blue and first aid in green. For six seconds after a reveal it shows the hunters too.
- **They look and listen.** Darkness and crouching shorten how far they see; sprinting carries through the streets.
- **The weather** changes every hour. Rain and storms cover the sound of your steps, fog shortens how far they see.
- **Buildings** have doors to the street and to the alley. Hunters see in through the windows, and come in after you.
- **They search.** Lose them and they check the places near where they last saw you.
- **They get up again.** A beaten hunter is out cold for a while, not for good.
- **More arrive** as the hours pass, up to six.

On a computer: WASD, drag the mouse to look, Shift to sprint, J punch, Q roll, C crouch, Space jump, E use.

## Roadmap

- [x] **Step 1.** New game: the city, the clock and the money, hunters, hiding, basic fighting
- [x] **Step 2.** More realistic city: photographed materials, buildings to go inside, weather
- [ ] **Step 3.** Deeper fighting and weapons
- [ ] **Step 4.** Hunters with their own skills; being captured alive, and breaking free
- [ ] **Step 5.** Safe houses, shops, a phone, spending the money, vehicles
- [ ] **Step 6.** Final sound, menus and polish for the Play Store

## For developers

Made with [Godot 4.8](https://godotengine.org). Open the folder in the editor and press play.

```bash
godot --headless --import
godot --headless --fixed-fps 60 -s tests/run.gd
godot --fixed-fps 60 --resolution 1600x720 -- --shots="$PWD/shots"
```

| Folder | Contents |
| --- | --- |
| `scripts/` | The game: `match.gd` rules, `city.gd` streets, `inside.gd` buildings, `runner.gd` player, `hunter.gd` hunters, `weather.gd` |
| `shaders/` | Buildings with real rooms behind the glass, wet streets, lamps, sky |
| `tools/art/` | Scripts that make the people, cars, textures, sounds and icons |
| `tests/` | Automatic tests, also run by GitHub on every change |

Third-party assets are listed in [assets/CREDITS.md](assets/CREDITS.md).
