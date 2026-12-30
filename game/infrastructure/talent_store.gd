extends RefCounted

var file := "user://talents_v1.cfg"
var writable := true

func restore(sim: GarageSim) -> bool:
    var config := ConfigFile.new()
    if not FileAccess.file_exists(file): return true
    writable = false
    if config.load(file)!=OK: return false
    var total = config.get_value("profile","total",0)
    var mask = config.get_value("profile","mask",-1)
    if not (total is int and mask is int and total in range(1,10) and mask in range(512)): return false
    writable = sim.load_talents(total,mask)
    return writable

func save(profile: Dictionary) -> bool:
    if not writable: return false
    var config := ConfigFile.new()
    config.set_value("profile","total",profile.total)
    config.set_value("profile","mask",profile.mask)
    var temp := file+".tmp"
    if config.save(temp)!=OK: return false
    return DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(file))==OK
