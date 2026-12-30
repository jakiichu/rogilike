extends Node3D
# Rigged goblin loaded from a GLB at runtime through GLTFDocument. The project
# already reads PNG art directly from res://, so the model also skips the editor
# import step and works as soon as the file sits in art/models.

const MODEL_PATH := "res://art/models/goblin_rigged.glb"
const LOOPS := ["Goblin_Idle", "Goblin_Run", "Goblin_WallRun", "Goblin_Fall", "Goblin_Slide"]
const FADE := 0.08

var loaded := false
var player: AnimationPlayer
var clips := {}       # short name ("Run") -> real animation name
var clip := ""
var rate := 1.0
var body  # Runner; untyped so movement fields can be read without a compile cycle

func _init() -> void:
    if not FileAccess.file_exists(MODEL_PATH):
        push_warning("Goblin model missing: %s" % MODEL_PATH)
        return
    var bytes := FileAccess.get_file_as_bytes(MODEL_PATH)
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    var err := doc.append_from_buffer(bytes, MODEL_PATH.get_base_dir(), state)
    if err != OK:
        push_warning("Goblin model not loaded: %s" % err)
        return
    var scene := doc.generate_scene(state)
    if scene == null:
        return
    # Blender faces -Y, which glTF exports as +Z; the game treats -Z as forward.
    scene.rotation.y = PI
    add_child(scene)
    loaded = true
    player = scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
    if player == null:
        return
    for anim_name in player.get_animation_list():
        var key := anim_name
        var slash := key.rfind("/")
        if slash >= 0:
            key = key.substr(slash + 1)
        if key.begins_with("Goblin_"):
            key = key.substr(7)
        clips[key] = anim_name
    for short in LOOPS:
        if clips.has(short):
            player.get_animation(clips[short]).loop_mode = Animation.LOOP_LINEAR

func _ready() -> void:
    play("Idle", 1.0, true)

func play(short: String, speed := 1.0, restart := false) -> void:
    if player == null or not clips.has(short):
        return
    var anim: String = clips[short]
    if anim == clip and not restart and is_equal_approx(rate, speed) and player.is_playing():
        return
    clip = anim
    rate = speed
    player.play(anim, 0.0 if restart else FADE)
    player.speed_scale = speed

func current() -> String:
    return clip

func _physics_process(_delta: float) -> void:
    if player == null or body == null:
        return
    var flat := Vector2(body.velocity.x, body.velocity.z).length()
    if body.slamming:
        play("Fall", 1.0)
    elif body.running_wall:
        play("WallRun", 1.0)
    elif body.sliding or body.dash_left > 0:
        play("Slide", 1.0)
    elif not body.is_on_floor():
        play("Jump" if body.velocity.y > 0.0 else "Fall", 1.0)
    elif flat > 1.0:
        play("Run", clampf(flat / 10.0, 0.6, 2.2))
    else:
        play("Idle", 1.0)
