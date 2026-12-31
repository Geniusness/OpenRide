class_name BeatStageAudio
extends RefCounted
## Private analyzer bus. No microphone, media capture or network access.
const BUS := "BeatRide Visualizer"
const BANDS := [25.0,48.0,75.0,115.0,180.0,280.0,440.0,700.0,1100.0,1750.0,2800.0,4500.0,7200.0,11500.0,18000.0]

static func setup(send_to: String) -> String:
	var index := AudioServer.get_bus_index(BUS)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count-1
		AudioServer.set_bus_name(index,BUS)
		var effect := AudioEffectSpectrumAnalyzer.new()
		effect.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_2048
		effect.buffer_length = 0.1
		AudioServer.add_bus_effect(index,effect)
	var target := send_to if send_to != BUS and AudioServer.get_bus_index(send_to) >= 0 else "Master"
	AudioServer.set_bus_send(index,target)
	return BUS

static func sample() -> PackedFloat32Array:
	var bins := PackedFloat32Array()
	bins.resize(BANDS.size()-1)
	var index := AudioServer.get_bus_index(BUS)
	if index < 0:
		return bins
	var analyzer := AudioServer.get_bus_effect_instance(index,0) as AudioEffectSpectrumAnalyzerInstance
	if analyzer == null:
		return bins
	for i in bins.size():
		var v := analyzer.get_magnitude_for_frequency_range(BANDS[i],BANDS[i+1],AudioEffectSpectrumAnalyzerInstance.MAGNITUDE_MAX).length()
		# Logarithmic display scale, not calibrated sound levels.
		bins[i] = clampf((linear_to_db(maxf(v,0.000001))+65.0)/48.0,0.0,1.0)
	return bins
