<p align="center"><img src="docs/screenshots/01-title.webp" alt="Dead Hour title screen" width="100%"></p>

<h1 align="center">DEAD HOUR</h1>

<p align="center"><b>Every night at three the city stops for an hour. Nobody remembers it. People go missing in it. You are awake.</b></p>

<p align="center">
<a href="https://github.com/adashwanideveloper/game_free_time/releases/latest/download/Hunted24.apk"><img src="https://img.shields.io/badge/Android-Install%20APK-ff4632?style=for-the-badge&logo=android&logoColor=white" alt="Install APK"></a>
<a href="https://github.com/adashwanideveloper/game_free_time/actions/workflows/build.yml"><img src="https://img.shields.io/github/actions/workflow/status/adashwanideveloper/game_free_time/build.yml?branch=main&style=for-the-badge&label=build" alt="Build status"></a>
</p>

## The story

Your sister Mira has been gone for a week, and nobody else remembers that you had one. On her desk lies a watch, ticking.

*"You always sleep through it. Everybody does. At three o'clock the city stops for an hour, and things walk about in it."*

Somebody sells that hour. Somebody pays for it. And men in dark coats are paid to silence anyone who stays awake. Five
nights, one missing girl, two endings. After that the nights go on, each worse than the last.

## Screenshots

All taken in the game itself.

| | |
| --- | --- |
| ![Followed](docs/screenshots/05-followed.webp) **Stay near people.** He will not touch you while they watch. | ![The dead hour](docs/screenshots/09-hollow.webp) **3:00.** Everyone has stopped. The Hollow have not. |
| ![The Keeper](docs/screenshots/11-keeper.webp) **The Keeper.** A clock for a face. He does not stop. | ![Bazooka](docs/screenshots/12-bazooka.webp) **Bazooka.** Not enough, perhaps, but a start. |
| ![Pistol](docs/screenshots/07-gun.webp) **Shoot.** Every bullet has to be found first. | ![Fight](docs/screenshots/06-fight.webp) **Fight.** They guard, and they come together. |
| ![The Mourner](docs/screenshots/10-mourner.webp) **The Mourner.** Do not look away from her. | ![Police](docs/screenshots/18-police.webp) **Police.** Shoot in public and they come for you. |
| ![Home](docs/screenshots/03-home.webp) **Home.** One chair too many. | ![A note](docs/screenshots/04-note.webp) **Clues.** Each one is also a checkpoint. |
| ![Diner](docs/screenshots/15-diner.webp) **The diner.** Mira did her homework here. | ![Pawn shop](docs/screenshots/20-pawn-shop.webp) **The pawn shop.** Every building is open. |
| ![Clock shop](docs/screenshots/14-clocks.webp) **The clock shop.** Its owner has not slept for years. | ![Street](docs/screenshots/02-street.webp) **The city.** People, rain and lit windows. |

## Install on Android

1. On your phone, open **[Hunted24.apk](https://github.com/adashwanideveloper/game_free_time/releases/latest/download/Hunted24.apk)**. GitHub builds it automatically from the `main` branch.
2. Open the downloaded file and allow installing from your browser when Android asks.
3. Later versions install from inside the game: **Check for updates** on the title screen. The first time, Android asks you to allow installs from the game.

The file keeps its old name so that the update button of earlier versions still finds it. All builds are on the [releases page](https://github.com/adashwanideveloper/game_free_time/releases).

## How to play

Follow the gold mark. There is no hurry: an hour in the city is four minutes of play, and the clock waits for you, until three.

| Control | What it does |
| --- | --- |
| Left thumb | Move. Push past the ring to sprint, which costs stamina |
| Drag elsewhere | Look around |
| Big button | Strike, shoot or throw, whatever is in your hand |
| Cross-hair, round arrow | Aim and reload, when you hold a gun |
| Two arrows | Change weapon |
| Lantern | Torch on and off. The Hollow come to light |
| Roll arrow | Roll. Blows miss you while you roll |
| Crouching figure | Sneak. Silent, harder to see, and one blow from behind ends a fight |
| Double arrow | Jump |
| Hand, eye, bubble | Take, hide, heal, read or talk |

- **People** are your shield. Hunters only follow while somebody watches. In an empty alley or house they attack.
- **Police** come when someone sees a fight. They chase hunters away, and arrest you if you did the shooting.
- **Weapons** lie in different places: a pistol at the pawn shop, blades and crowbars at the hardware shop, a rifle at the gun shop, grenades and a bazooka in garages.
- **Hunters** guard, circle, shoot and search. Bare hands usually lose against two of them.
- **The dead hour.** The lights go out and everyone freezes. Your watch chimes and gives you away. The Hollow are many. The Mourner moves only while you look away. The Keeper cannot be killed until the story lets you.

On a computer: WASD, drag the mouse to look, Shift to sprint, J attack, K aim, R reload, Tab change weapon, F torch, Q roll, C crouch, Space jump, E use.

## Roadmap

- [x] **Step 1.** The city, hunters, hiding, basic fighting
- [x] **Step 2.** Photographed materials, buildings to go inside, weather
- [x] **Step 3.** Dead Hour: a new story, people, police, horrors, weapons, every building open
- [ ] **Step 4.** More nights and horrors, more kinds of buildings, moving cars
- [ ] **Step 5.** Final polish for the Play Store

## For developers

Made with [Godot 4.8](https://godotengine.org). Open the folder in the editor and press play.

```bash
godot --headless --import
godot --headless --fixed-fps 60 -s tests/run.gd
godot --fixed-fps 60 --resolution 1600x720 -- --shots="$PWD/shots"
```

| Folder | Contents |
| --- | --- |
| `scripts/` | The game: `story.gd` nights and clues, `city.gd` streets, `inside.gd` buildings, `crowd.gd` people, `runner.gd` player, `hunter.gd`, `creature.gd`, `officer.gd`, `arms.gd` weapons |
| `shaders/` | Buildings with real rooms behind the glass, wet streets, lamps, sky |
| `tools/art/` | Scripts that make the people, cars, textures, sounds and icons |
| `tests/` | Automatic tests, also run by GitHub on every change |

Third-party assets are listed in [assets/CREDITS.md](assets/CREDITS.md).
