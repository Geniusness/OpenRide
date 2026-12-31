# BeatRide Studio

A local desktop companion for the BeatRide mini-game in OpenRide. Original
UI and chart-analysis code, under the repository's Apache-2.0 license.

## Start Studio

Download `BeatRideStudio.html` from this folder (GitHub's Download raw file
button), then open it in a current Chrome or Edge browser. The standalone
page contains all application code and a background analysis worker. No
installation, internet connection, backend, login, or audio upload is needed.
Browser support for local-file workers and audio codecs varies. If the
standalone page cannot initialize, serve the source directory from a loopback
server instead:

```sh
cd tools/beatride-studio
python -m http.server 8765 --bind 127.0.0.1
```

Open http://127.0.0.1:8765/ and leave the server running while using Studio.

## Workflow

1. Drop MP3, OGG or WAV files or a directory onto the import area, or use
   **Choose files** / **Folder**. Duplicate filenames are rejected; rename
   those files before importing. Files are processed sequentially.
2. Select a song. The analyzer estimates a repeating tempo and beat grid
   based on band energy and onset periodicity, calculates relative musical
   activity, and generates a chart. Titles and artists initially come from
   filenames (`Artist - Title.ext`); correct them as needed.
3. Preview using Play, seek, overview and zoom. If the estimated grid is off,
   enter BPM, grid offset and cadence yourself. **Analyze audio** recalculates
   the estimates without changing existing notes. **Generate chart** replaces
   the current song's chart with Easy (every fourth beat), Standard (every other beat) or Hard (every beat) density. Lane changes occur on longer musical blocks, not every pulse. Generated charts reserve at least 2.5 seconds after the preceding pulse or sustain ends for the rider to adjust resistance; other pulses stay on the beat grid. Very long charts may use a coarser grid to stay within limits. It will
   ask before overwriting existing edits.
4. Click a note or navigate Previous/Next to edit its time, lane, target RPM,
   or hold length. Click a blank grid spot or enter values to add a note.
   Delete and Shift chart are also supported. Each edit is validated against
   BeatRide's constraints before being applied.
5. Reorder tracks using arrows. **Export playlist** downloads the version-1
   `library.json` manifest; **Export this song** makes a one-track manifest.
   Keep the original audio files (with unchanged filenames) and manifest in
   the same folder. Studio never exports or modifies the audio itself.
6. To resume editing, open a previously exported chart library, then import
   the original audio files by exact filename to relink them. Export before
   closing the page; audio and edits are held in memory, not cloud storage.

## Play using OpenRide

- Copy the manifest and music to BeatRide's `user://beatride/` directory
  (provisioning on Android is still manual, not part of Studio).
- Desktop simulation can point at a manifest directly:
  `godot --path games -- --beatride-library=/absolute/path/library.json`
- Select Games > BeatRide > Local library, and One song or Playlist.
- Studio chart difficulty changes note density; the game's Easy/Standard/Hard
  selector changes hit timing/cadence tolerance. Workout intensity remains
  separate. Only the currently generated chart per song is exported; multiple
  difficulty variants per track and instant in-game chart switching are not
  yet implemented.

## Development

```sh
node test-core.js
python build.py
```

Edit the modular source, then rebuild the standalone HTML. Analysis is in
`core.js`; no network libraries, third-party audio binaries or proprietary
music are bundled. The analyzer assumes a relatively steady beat (automatic
search approximately 100–195 BPM); manual BPM correction supports 40–240.
It cannot reliably distinguish every half/double tempo, variable tempo,
beat offset or musical section, and energy changes are not explicit
verse/chorus/drop labels. Check timing manually and use the offset controls.
Limits: local audio only, 150 MiB per input file, 4–3600 seconds, 1–7200 notes
per song, 4 MiB manifest. Very large tracks may exceed the browser's memory.

No music streaming or extraction, bike deployment, Android importer, or
personal-best database is implemented by Studio. OpenRide's existing
game-level scoring remains available; per-song personal bests are pending.

Version 0.10 includes optional per-note energy phase cues (build, recovery, drop)
on generated charts. These are estimates from local multiband energy changes,
not verified musical section labels. Existing chart timing and audio files
remain compatible. The core also exposes annotate(track, analysis) to tag an
existing note list without changing its authored timestamps, lanes or cadence.
