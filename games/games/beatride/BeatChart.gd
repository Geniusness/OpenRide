class_name BeatChart
extends RefCounted
## A local, user-authored chart. No network requests, audio extraction or subscription bypass.
const MAX_DURATION := 3600.0
const MAX_NOTES := 7200

static func read_library(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"tracks": [], "error": "No chart library found. Use the silent training mode or add a library."}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 4 * 1024 * 1024:
		return {"tracks": [], "error": "Chart library unreadable or too large."}
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary or data.get("version", 0) != 1 or not data.get("tracks") is Array:
		return {"tracks": [], "error": "Expected a version 1 chart library."}
	var tracks: Array[Dictionary] = []
	for raw in data.tracks:
		var parsed := parse_track(raw, path.get_base_dir())
		if parsed.has("error"):
			return {"tracks": [], "error": str(parsed.error)}
		tracks.append(parsed)
	return {"tracks": tracks, "error": ""}

static func number(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(float(v))

static func parse_track(raw: Variant, folder: String = "") -> Dictionary:
	if not raw is Dictionary or not raw.get("title") is String or str(raw.title).strip_edges().is_empty():
		return {"error": "Track needs a title."}
	if not raw.get("artist", "") is String or not raw.get("audio", "") is String:
		return {"error": "Artist and audio must be text."}
	var duration = raw.get("duration", 0)
	if not number(duration) or float(duration) < 4.0 or float(duration) > MAX_DURATION:
		return {"error": "Invalid track duration: " + raw.title}
	var notes = raw.get("notes", [])
	if not notes is Array or notes.is_empty() or notes.size() > MAX_NOTES:
		return {"error": "Track needs 1–7200 notes: " + raw.title}
	var clean: Array[Dictionary] = []
	var previous_time := -3.0
	var previous_lane := -1
	var lane_since := 0.0
	for n in notes:
		if not n is Dictionary or not number(n.get("t")) or not number(n.get("lane")):
			return {"error": "Invalid note: " + raw.title}
		var t := float(n.t)
		var lane := int(n.lane)
		var rpm = n.get("rpm", 80)
		var hold = n.get("hold", 0.0)
		if t < 0.5 or t >= float(duration) or t <= previous_time or lane < 0 or lane > 4 or float(n.lane) != lane:
			return {"error": "Unsorted/out-of-range note: " + raw.title}
		if not number(rpm) or float(rpm) < 50 or float(rpm) > 110 or not number(hold) or float(hold) < 0 or float(hold) > 12 or t + float(hold) > float(duration):
			return {"error": "Invalid cadence or sustain: " + raw.title}
		if not clean.is_empty() and t < float(clean.back().t) + float(clean.back().hold):
			return {"error": "Overlapping sustain: " + raw.title}
		if previous_lane != lane:
			if previous_lane != -1 and t - lane_since < 1.5:
				return {"error": "Resistance lanes must last at least 1.5 seconds: " + raw.title}
			lane_since = t
		var kind = n.get("kind", "")
		if not kind is String or kind not in ["", "pulse", "flow", "charge"] or (kind in ["flow","charge"] and float(hold) <= 0.0):
			return {"error": "Invalid challenge type or duration: " + raw.title}
		var item := {"t": t, "lane": lane, "rpm": float(rpm), "hold": float(hold)}
		if kind != "":
			item.kind = kind
		clean.append(item)
		previous_time = t
		previous_lane = lane
	var audio := str(raw.get("audio", ""))
	if not audio.is_empty():
		# Only files beside the manifest; no URL, path traversal or arbitrary file read.
		if audio != audio.get_file() or audio.contains(":") or audio.contains("\\") or audio.get_extension().to_lower() not in ["mp3", "ogg", "wav"]:
			return {"error": "Audio must be an MP3, OGG or WAV filename beside the manifest."}
		audio = folder.path_join(audio)
	var parsed := {"title": str(raw.title), "artist": str(raw.get("artist", "")), "duration": float(duration), "notes": clean, "audio": audio}
	# Optional Studio timing metadata drives visuals only, never scoring.
	if number(raw.get("bpm")) and float(raw.bpm) >= 40.0 and float(raw.bpm) <= 240.0:
		parsed.bpm = float(raw.bpm)
	if number(raw.get("beat_offset")) and absf(float(raw.beat_offset)) <= 12.0:
		parsed.beat_offset = float(raw.beat_offset)
	return parsed

static func matching(tracks: Array, title: String, artist: String, duration: float) -> Dictionary:
	for track in tracks:
		if str(track.title).strip_edges().nocasecmp_to(title.strip_edges()) == 0 and str(track.artist).strip_edges().nocasecmp_to(artist.strip_edges()) == 0:
			if duration > 0 and absf(duration - float(track.duration)) <= 2.0:
				return track
	return {}

static func demo() -> Dictionary:
	var notes: Array[Dictionary] = []
	var lanes := [2, 1, 0, 1, 2, 3, 4, 3, 2, 1, 2, 3, 2, 1, 0]
	for phrase in lanes.size():
		# Practice also leaves time to turn the knob before a lane change.
		for n in (5 if phrase+1 < lanes.size() and lanes[phrase] != lanes[phrase+1] else 8):
			notes.append({"t": 3.0 + phrase * 6.0 + n * 0.75, "lane": lanes[phrase], "rpm": 75.0 + (phrase % 3) * 5.0, "hold": 0.5 if n == 4 else 0.0})
	return {"title": "Training circuit", "artist": "Silent practice", "duration": 94.0, "bpm":160.0, "beat_offset":0.0, "notes": notes, "audio": ""}
