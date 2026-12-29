extends RefCounted

var file := "user://yard_v1.cfg"

func read_best() -> float:
    var config := ConfigFile.new()
    if config.load(file) != OK: return 0.0
    return config.get_value("trial","best",0.0)

func save_best(seconds: float) -> void:
    var config := ConfigFile.new()
    config.set_value("trial","best",seconds)
    if config.save(file) != OK: push_warning("Не удалось сохранить рекорд")
