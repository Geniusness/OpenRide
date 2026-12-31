# BeatRide Desktop
Original standalone Godot simulator for the BeatRide mini-game. The simulator uses the exact same
`BeatChart.gd`, `BeatLogic.gd` and `BeatHighway.gd` files as OpenRide, with a desktop-only adapter.
It does not use OpenRide's Android bridge, connect to a bike, transmit telemetry or control resistance.

## Windows: first run

1. Extract the **BeatRide Desktop** ZIP into a normal writable folder.
2. Download the **standard** Windows edition of Godot 4.7 or 4.8 from
   https://godotengine.org/download/windows/ (no .NET version needed).
   Extract the Godot download. Copy its regular Godot executable into the
   extracted BeatRide Desktop folder, next to `launch.cmd`. You can also
   drag an existing Godot executable onto `launch.cmd`.
3. Double-click `launch.cmd` to import and run the game. First launch
   can take a little longer while Godot indexes the scripts.
4. Choose **Silent training circuit** to start without music. Or select
   a local song and enable **Continuous playlist** to play from the selected
   song onward. **Automatic rider (demo)** follows notes for you.

The launcher supports a Godot executable on PATH too. If Windows blocks
execution, inspect the downloaded files and run only software you trust.
No administrator privileges are needed.

## Music

Open the included BeatRideStudio.html in Chrome or Edge to generate or edit charts.
Put your own local MP3, OGG or WAV files alongside a version-1
`library.json` from BeatRide Studio in the `music` folder, or choose
**Open library…** to browse to the manifest elsewhere. The songs must be
beside the manifest with the exact filenames. No songs are included in the
source or generic package. The user-specific test package may contain a
private playlist manifest, but not the audio files.

## Controls

- **1–5**: jump to a resistance lane for quick testing.
- **[ / ]** or left/right: change resistance one percentage point.
- **Up/down** or **+ / −**: change simulated cadence.
- **A**: toggle automatic demonstration. Manually changing resistance
  or cadence automatically switches to keyboard mode.
- **P**: pause/resume. **Esc**: return to the menu.

Select any of the four visual themes and independent workout and game
difficulty settings before starting. Choose scoring: Hybrid, Rhythm, Cadence,
or Power. Pulse scores correct steering while pedaling; Flow (cyan) requires
the displayed cadence range; Charge (gold) requires the displayed power
threshold. Sustained sections award points continuously, with 65% qualifying
time needed to preserve combo. The original score stays even if you miss
part of a hold. On optional branching sections, select Recovery ×1,
Standard ×1.25 or Push ×1.5 with resistance; the first valid route locks.
Lane spacing is selectable (4/6/8/10 points); the default center 45% and
8-point spacing yield 29/37/45/53/61%. Transition markers may be omitted to
make room for wider lane changes, but beat times and source charts stay intact.
Simulated wattage is fictional and is not for real workout calibration.
Automatic demonstration does not represent a real effort or personal best.


## Developers

From the repository root:
```sh
python tools/beatride-desktop/build.py --output BeatRide-Desktop.zip
```
Extract it, then import `game/project.godot` with Godot or use:

```sh
godot --headless --editor --import --path "/path/BeatRide Desktop/game"
godot --path "/path/BeatRide Desktop/game"
```
Optional overrides and focused checks:
```sh
godot --path "/path/BeatRide Desktop/game" -- --beatride-library=/absolute/path/library.json
godot --headless --path "/path/BeatRide Desktop/game" --script test_desktop.gd
godot --headless --path "/path/BeatRide Desktop/game" -- --beatride-smoke
```
The local audio smoke check requires two or more MP3 songs and a manifest:
```sh
godot --headless --path "/path/BeatRide Desktop/game" -- "--beatride-library=/absolute/path/library.json" --beatride-audio-smoke
```

The standalone simulator is a development harness, not a replacement for the
OpenRide application. Physical hardware, Android release build, and actual
Windows visual rendering remain unverified. The packaged source is not a
compiled Windows executable; your local Godot installation runs it.

## Fantasy main stage

Original AI-generated fantasy festival architecture (no real festival or DJ depiction), three animated LED walls, 14-band local-audio spectrum, and beat-grid-reactive moving lights. Select Fantasy main stage and Normal or Reduced stage lighting. Reduced slows and dims the visual patterns; it does not change hit rules. The pre-rendered WebP texture and lightweight 2D effects are intended to keep GPU cost modest. Live audio frequency data only comes from BeatRide’s own local playback; external music can use the matched chart timing, not a captured stream. The full hardware render, live stage appearance and frame rate need a Windows/Bike+ playtest.

## Version 0.7
More prominent targets, challenge-specific shapes and hit effects; coordinated audio-reactive LED visuals and architectural lighting. Reduced mode dims/slows and simplifies the lighting, disables laser fans and removes particles. Charge scheduling is more regular on suitable higher-lane runs. Markers and resistance-change spacing are preserved. Demo simulation uses song-clock substeps so rendering stalls do not normally lose hits; auto miss diagnostics appear in the Godot console. Manual scoring still requires actual simulated keyboard input.


## Version 0.8
Selectable scoring, configurable wider resistance lanes, sustained challenges,
and selectable alternative routes. Long sections award continuous points.
Existing chart files and music are compatible. The original stage art remains;
branch trails, visual beat ticks, target readouts and transition warnings are
updated. Actual Bike+ and Windows visual checks remain pending for this build.

## Version 0.9
Dense beat markers appear in stable-lane sequences and sustained routes. Sustained checkpoint gems earn bonus points when you meet the current target, without changing the 65% hold clearance threshold. Lane-change gaps and existing music files/manifest are retained.

## Version 0.10

Lane changes 1–5 (default 2) hold resistance choices for longer blocks, while dense scoring continues. Tempo adaptive (default) reduces the selected center for higher authored cadence; Fixed keeps the original center. Eight-point spacing is unchanged. Build, Recovery and Drop are special sustained Flow/Charge cues. New Studio energy annotations are optional; legacy beatmaps remain usable. The stage now has a layered glass highway and dimensional markers. No automatic resistance adjustment. Desktop menu and rules use the same logic as the Bike+ preview.

Local playlists have a four-second silent countdown between songs. During
the break the next song's target resistance is visible and no points accrue.
