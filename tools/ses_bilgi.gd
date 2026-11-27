extends SceneTree
func _init() -> void:
	for f in DirAccess.get_files_at("res://sfx"):
		if f.ends_with(".wav"):
			var s: AudioStreamWAV = load("res://sfx/" + f)
			var peak := 0
			var d := s.data
			var step := 2 if s.format == AudioStreamWAV.FORMAT_16_BITS else 1
			for i in range(0, d.size() - 1, step * 8):
				peak = maxi(peak, absi(d.decode_s16(i)))
			print("%-28s %.2fs %dHz st=%s peak=%.2f" % [f, s.get_length(), s.mix_rate, s.stereo, peak / 32768.0])
	quit()
