extends Node3D
# Rigged goblin loaded from a GLB at runtime through GLTFDocument. The project
# already reads PNG art directly from res://, so the model also skips the editor
# import step and works as soon as the file sits in art/models.
# Clips are retargeted from Quaternius' CC0 Universal Animation Library.

const MODEL_PATH := "res://art/models/goblin_rigged.glb"
const LOOPS := ["Idle", "Jog", "Run", "Air", "Slide"]
const FADE := 0.08
const LAND_TIME := 0.34
const ROLL_TIME := 0.42
const SLIDE_START_TIME := 0.36
const SLIDE_EXIT_TIME := 0.32

var loaded := false
var player: AnimationPlayer
var hand: Node3D   # BoneAttachment3D on hand.R, weapons are parented here
var clips := {}       # short name ("Run") -> real animation name
var clip := ""
var rate := 1.0
var body  # Runner; untyped so movement fields can be read without a compile cycle
var land_timer := 0.0
var roll_timer := 0.0
var slide_timer := 0.0
var slide_exit_timer := 0.0
var was_grounded := true
var was_dashing := false
var was_sliding := false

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
    var skel := scene.find_child("Skeleton3D", true, false) as Skeleton3D
    if skel != null:
        var attachment := BoneAttachment3D.new()
        attachment.bone_name = "hand.R"
        skel.add_child(attachment)
        hand = attachment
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

# Parent a node (weapon holder) to the right hand so it follows the animation.
func hold(node: Node3D) -> void:
    if hand != null:
        hand.add_child(node)
        var grip := preload("res://presentation/melee_grip.gd").new()
        grip.holder = node
        hand.get_parent().add_child(grip)
    else:
        add_child(node)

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

func _physics_process(delta: float) -> void:
    if player == null or body == null:
        return
    var grounded: bool = body.is_on_floor()
    var landed: bool = grounded and not was_grounded
    if landed:
        land_timer = LAND_TIME
    elif grounded:
        land_timer = maxf(0.0, land_timer - delta)
    var took_off: bool = not grounded and was_grounded
    if took_off:
        roll_timer = 0.0
    was_grounded = grounded

    var dashing: bool = body.dash_left > 0
    var dash_started: bool = dashing and not was_dashing
    if dash_started:
        roll_timer = ROLL_TIME
    elif roll_timer > 0.0:
        roll_timer = maxf(0.0, roll_timer - delta)
    was_dashing = dashing

    var sliding: bool = body.sliding
    var slide_started: bool = sliding and not was_sliding
    if slide_started:
        slide_timer = SLIDE_START_TIME
        slide_exit_timer = 0.0
    elif sliding:
        slide_timer = maxf(0.0, slide_timer - delta)
    elif was_sliding:
        slide_exit_timer = SLIDE_EXIT_TIME
    elif slide_exit_timer > 0.0:
        slide_exit_timer = maxf(0.0, slide_exit_timer - delta)
    was_sliding = sliding

    var flat := Vector2(body.velocity.x, body.velocity.z).length()

    if body.slamming:
        play("Air", 1.4)
    elif body.running_wall:
        play("Run", 1.1)
    elif not grounded and body.velocity.y > 2.0:
        play("Jump", 2.0, took_off)
    elif dashing or roll_timer > 0.0:
        # Dash lasts 0.16 s; stretch the roll over ROLL_TIME so the tumble reads.
        play("Roll", clip_length("Roll") / ROLL_TIME, dash_started)
    elif sliding:
        if slide_timer > 0.0:
            # Brief entry drop before the looping slide pose.
            play("SlideStart", 1.0, slide_started)
        else:
            play("Slide", 1.0)
    elif slide_exit_timer > 0.0:
        play("SlideExit", clip_length("SlideExit") / SLIDE_EXIT_TIME, slide_exit_timer >= SLIDE_EXIT_TIME)
    elif not grounded:
        play("Air", 1.0)
    elif land_timer > 0.0:
        play("Land", 1.5, landed)
    elif flat > 1.0:
        # Jog below ~12 m/s, full sprint above it.
        var sprint := flat > 12.0
        play("Run" if sprint else "Jog", clampf(flat / (10.0 if sprint else 6.0), 0.8, 1.6))
    else:
        play("Idle", 1.0)

func clip_length(short: String) -> float:
    if player == null or not clips.has(short):
        return 1.0
    return maxf(0.05, player.get_animation(clips[short]).length)
