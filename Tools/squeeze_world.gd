extends SceneTree
## world.bin -> the same bytes, zstd-compressed (first 8 bytes: real size). Run after export_world.py.
func _initialize() -> void:
	var p := "res://assets/world/world.bin"
	var b := FileAccess.get_file_as_bytes(p)
	if b.size() > 2000000:
		var z := b.compress(FileAccess.COMPRESSION_ZSTD)
		var out := PackedByteArray()
		out.resize(8)
		out.encode_u32(0, b.size())
		out.append_array(z)
		var f := FileAccess.open(p, FileAccess.WRITE)
		f.store_buffer(out)
		f.close()
		print("world.bin %d -> %d KB" % [b.size() / 1024, out.size() / 1024])
	quit()
