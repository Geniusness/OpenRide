# BeatRide — rhythm cycling prototype (2026-12-30)

BeatRide is an original mini-game within OpenRide, not a clone of another game's assets, charts or UI. OpenRide's Apache 2.0 license and notices remain intact. The design uses its Godot 4.7.2 Compatibility renderer, Game hooks, InputBus, Session and Effort scoring; it never sends resistance commands to the bike.

## How to play
1. Enter Games > BeatRide. Select music source, theme, and one song or playlist.
2. Under More options, select difficulty mode, workout intensity and a comfortable resistance center; the existing Easy/Standard/Hard selector controls game difficulty.
3. Keep resistance within the five adjustable resistance bands (4, 6, 8 or 10 percentage points apart), shown at the hit line. Pulse markers require the correct lane while actively pedaling; Flow intervals require cadence in the displayed range; Charge intervals require the displayed FTP-relative power threshold. All use the selected lane and award bounded points.
4. Start with **Silent practice** to test without needing a music library. On desktop, use OpenRide's existing [ / ] keys for resistance, +/- for cadence, P for pause and Esc to end. For one song, choose Open length to avoid a timed hard stop. A playlist session can end when the rider chooses.

The four themes are Neon festival, Fantasy main stage, Retro arcade and Performance. Fantasy main stage uses an original AI-generated architectural plate, three programmatically animated LED displays, a dedicated 14-band local-audio analyzer and beat-grid lighting. Normal and Reduced stage lighting are selectable. External playback uses chart timing only, not captured music. The prior v0.7 preview ran on the Bike+; v0.8 rendering and performance still need a device playtest. The three difficulty modes are Separate (independent workout intensity and timing), Combined (Easy/Standard/Hard also selects intensity), and Adaptive (adjusts timing/cadence tolerance, not physical effort). Settings are stored per rider by OpenRide's GameOptions.

## Music sources
**Music app** (default) is designed to accompany the rider's own authorized Android music playback, including YouTube Music if its native app exposes sufficient MediaSession metadata and playback timing. Play a song in your music app, enable OpenRide notification access, and return to the game. BeatRide adds optional media identity, duration, sample timestamp, position, speed and actual-playing state to the existing bridge message. It estimates position from that sample, handles pause and buffering, and does not score unmatched tracks or unreported timing. It never downloads or captures streaming audio, strips video, bypasses subscription features or creates charts for protected streams. Device compatibility and timing remain unverified. External play/pause and next remain under the app's music controls; pausing gameplay does not automatically pause an independent external player.

**Local library:** One or more authorized local MP3, OGG or WAV tracks alongside a version-1 JSON manifest; charts are user-provided or prepared offline from audio the user supplies. The local audio clock drives gameplay. A playlist advances through the manifest once. No server required. Initial file provisioning is intentionally manual, not a full Android file-import experience.

**Silent practice:** Built-in original training pattern, no song or bundled music. It is a mechanical practice chart, not synchronized to any external music.

## Chart library
Default path: `user://beatride/library.json` (Godot app data directory). Desktop override:
```sh
godot --path games -- --beatride-library=/absolute/path/library.json
```
Use OpenRide's Games hub and select BeatRide. Example manifest with an illustrative *original test chart*, not a commercial song:
```json
{
  "version": 1,
  "tracks": [
    {
      "title": "My original track",
      "artist": "Me",
      "duration": 12,
      "audio": "my-track.ogg",
      "notes": [
        {"t": 2.0, "lane": 2, "rpm": 80},
        {"t": 4.0, "lane": 1, "rpm": 80},
        {"t": 7.0, "lane": 1, "rpm": 85, "hold": 2.0},
        {"t": 10.0, "lane": 2, "rpm": 80}
      ]
    }
  ]
}
```
Notes use seconds, lane 0–4, cadence 50–110 RPM, optional hold length in seconds and optional kind ("pulse", "flow", "charge"); Flow and Charge require a positive hold duration. Titles and artists must match media metadata (case-insensitive), and the source duration must be within two seconds of the chart. A library may omit audio for external playback; no file is fetched. Resistance lane runs must last at least 1.5 seconds before another lane change; repeated pulses inside a lane can be substantially closer. Studio-generated charts reserve at least 2.5 seconds of clear space before each new lane; the highway shows a transition countdown; overlapping holds, invalid numbers and paths are rejected. Track IDs and version-specific matching or calibration will need a more robust library manager.

## Development decisions and limitations
- Use a lightweight 2D procedural track and isolated rules rather than forking Cadence Karaoke's 3D scene/audio engine. This keeps original art, low GPU complexity and the existing framework.
- Add only a new game/catalog entry and additive music metadata; preserve existing games, sensor code, recording, and upstream license.
- No automatic resistance or multiplayer. Keep the game out of random circuits (custom plans can still include it).
- Score v2 is a prototype; denser charts award more points per minute and star threshold tuning, per-song leaderboards and adaptive-rider calibration are pending. Stars and game results use the existing OpenRide scoring system, not a normalized per-song high-score database.
- BeatRide Studio now provides local batch audio analysis, a chart generator/editor, playback preview, and playlist export. See [Studio instructions](../tools/beatride-studio/README.md). Android Storage Access Framework importing, accessible source switching, per-song bests and real-device verification remain next milestones.
- Full OpenRide clone/build unavailable in this execution environment (GitHub direct Git transport restricted); original files are edited through the GitHub connector. Only a focused Godot 4.8 harness and pure rules checks were executed. The actual pinned Godot 4.7.2 project, Kotlin compilation, visual rendering and hardware/media-session behavior still need validation. Nothing was installed on a bike.

## Desktop simulator

[BeatRide Desktop](../tools/beatride-desktop/README.md) is an isolated Windows-friendly Godot test harness using the same chart parser, rules and note highway, with keyboard controls and an automatic rider. It can load the existing Studio playlist, play local music, switch themes, test timing settings and show song results. It does not require the Android bridge and does not connect to a physical bike. Build the downloadable source package with `python tools/beatride-desktop/build.py --output BeatRide-Desktop.zip`.

## Focused test
```sh
godot --headless --path games --script res://tests/beatride/beatride_smoke.gd
```
OpenRide registry, hub catalog and bridge contract tests should also run when the full toolchain is available.

## Scoring v2 (desktop 0.6)
- Pulse: 80–120 base points depending on lane, while actively pedaling. No cadence or power bonus is required.
- Flow (cyan): remain in the target cadence band and lane for at least 65% of the interval. Charge (gold): remain in the lane at or above a rider-relative power threshold for at least 65% of the interval. Each awards up to 100 base points, scaled by qualifying time. Excess power does not increase points.
- All successful markers build a shared combo, increasing the multiplier by 0.25 every eight successes up to 2×; misses reset the combo. Separate category totals appear in the HUD and results. Accuracy counts cleared markers.
- Existing charts automatically get mixed challenges on selected stable lane runs. The first and last markers of a run stay Pulse; interior intervals can become Flow or Charge. Original times, lanes and marker count remain unchanged, and transition gaps are preserved. This is a deterministic mapping from existing chart structure, not detection of musical drops. An explicit per-marker kind overrides the automatic assignment.
- Old OpenRide bests are kept separate via the v2 variant key. Alternative routes and song-specific personal-best storage are not yet implemented. The desktop simulation uses fictional watts and a provisional 150 W FTP. Real-bike target calibration and star thresholds still need a device playtest.

## Visual and timing update (desktop 0.7)
- Fantasy stage: coordinated radial LED blooms, interweaving frequency-reactive ribbons, mirrored spectral elements, broad layered beams, architectural washes, floor reflections and slow sweeping laser fans. Reduced mode dims/slows the effects, simplifies geometry and disables laser fans and sparks. No strobing or real-time 3D rendering.
- Highway: Pulse hexagon, Flow cyan rectangle/trail, Charge gold chevron; illuminated edges and short scoring sparks. A raised reticle no longer hides lane resistance labels. Compact side HUD shows current versus target, a countdown, hold progress and separate full-name score categories.
- Revised mixed challenge scheduling introduces Charge on the first eligible stable higher-lane run and subsequent eligible runs at least 32 seconds after the last generated charge marker; Flow is distributed among other stable runs. Original chart marker timestamps, count and resistance lanes are retained. Explicit author kinds stay unchanged. OpenRide score variant is v3 so v2 results remain separate.
- The desktop auto demo now advances simulated inputs in bounded substeps using the song clock rather than render delta. Manual rider scoring remains sensor/input-driven. The simulator logs auto misses to help investigate actual local timing errors. A local screenshot showing lower accuracy could not be reproduced exactly; the isolated irregular-frame simulation passes.
- Focused tests cover the five-song private manifest, all three timing levels at a 45% center, periodic 400 ms frame stalls, positive Flow and Charge results, the scene transport, manual steering and local audio spectrum. Full graphical verification on Windows and real Bike+ performance remain outstanding.


## Scoring and routes (desktop and Bike+ preview 0.8)

- Choose Hybrid (default), Rhythm, Cadence or Power independently of workout intensity and game difficulty. Rhythm uses lane markers; Cadence emphasizes sustained Flow; Power emphasizes sustained Charge; Hybrid alternates sustained challenges with beat-marker sequences. Explicitly authored challenge kinds remain intact. Pulse means a correct-lane beat marker while pedaling, not heart rate or a cadence sprint.
- Existing untyped charts are grouped into stable lane runs. Sustained sections start as 5–24-second intervals and can be shortened to at least 3 seconds by lane transition allowances. Original beat timestamps remain as visual ticks within the interval. Early markers may be omitted to allow resistance changes; the manifest is not rewritten. This is structural grouping, not musical drop detection.
- Route choice (on by default) occasionally offers three alternative adjacent lanes for a single sustained interval. Recovery ×1, Standard ×1.25, Push ×1.5. The first valid lane entered while pedaling during the interval locks the choice. Changing lanes mid-hold pauses scoring rather than collecting points from multiple routes.
- Qualifying time earns 90 base points per second, then route and combo multipliers. At least 65% qualifying time clears the interval for combo; partial points are retained even when the interval is not cleared. Accuracy is weighted by interval time and pulse count. Cadence/Power modes award one quarter of normal pulse points. Charge thresholds scale with lane and configured FTP-relative intensity; excess watts do not multiply points.
- New rider settings default to center 45%, spacing 8 points (29/37/45/53/61% lane centers); existing saved center settings may remain in place. All are adjustable. Far-right lanes require greater resistance. Transitions reserve at least 2.5 seconds, more for wider or multiple lane changes, with 5–8 seconds of visual look-ahead.
- New score variant v4 keeps this scoring separate from previous bests. The festival stage artwork is retained; route trails, labels, and current-target readouts are updated. Real Bike+ tuning and performance are still pending. No automatic resistance control.

## Version 0.9 — denser beat checkpoints

- Automatically generated stable-lane marker sequences insert a midpoint gameplay marker for intervals of 0.60–1.50 seconds. Explicit authored challenge types stay as supplied; lane transition gaps are unchanged.
- Automatically generated sustained sections have prominent checkpoint gems at the original interior beat markers and eligible midpoints. Each qualifying crossing grants 25 base points, scaled by the existing route and combo multipliers, in addition to continuous hold scoring. Checkpoints do not add combo or change the hold accuracy/clear calculation. Invalid effort, changing the locked route, and past timestamps cannot earn checkpoint points.
- Score variant v5 separates the denser chart scores from earlier versions. Existing private charts do not need to be rewritten. The stage and route art remain unchanged.

## Version 0.10 — fewer lane changes, music-aware challenges and dimensional highway

- **Lane changes 1–5** is separate from timing difficulty and workout intensity. Generated charts use dwell windows of 60–90, 30–60 (default), 20–30, 10–20 or 6–12 seconds. Boundaries prefer existing lane transitions; gaps and unchanged lanes can reduce actual change counts. No compulsory change inside a block. An offered three-lane route locks across every marker in that block (not only one sustain), releasing at its next boundary. Explicitly authored challenge charts keep their choices.
- **Tempo adaptive** (default) lowers the resistance center by 0.45 points per authored median RPM above 65, capped at 15 points and bounded by the chosen spacing. The center is computed once per song, never changes during the song, and does not control the bike. Charge targets scale modestly with the reduced center (minimum 75% of the fixed target). Fixed preserves the original calibration. Eight-point spacing remains default.
- **Build** ramps the cadence target, **Recovery** scores sustained comfortable pedaling above a lower target, **Drop** is a sustained power target. These reuse the Flow/Charge scoring buckets; Rhythm is the familiar correct-lane pulse. Optional per-note phase cues from local audio energy analysis align challenge changes to musical phrases; old charts use the original energy-ranked lanes as a rough proxy. Energy cues are heuristic, not guaranteed musicological sections. Explicit challenge kinds are respected.
- Stage art and reactive screens are retained. The highway has layered reflective glass, recessed illuminated rails, dimensional beveled crystals with depth and highlights, redesigned sustained ribbons and restrained animations. Reduced lighting remains available. These are lightweight 2D effects, not physically rendered real-time 3D. Bike+ frame rate and appearance need device testing.
- Bike+ setup keeps six primary options; calibration and stage appearance have two separate More options pages with touch-sized navigation. Sensor code and music storage are unchanged. v6 score variant separates new scores from old ones.
- Local continuous playlists have a four-second silent intermission with the next track title, target lanes and countdown. No points are earned during this period. Pausing the ride pauses the countdown; external music apps still own their playback timing.
