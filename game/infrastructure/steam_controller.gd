extends RefCounted

# Steam Input's Gamepad + Mouse template exposes a virtual Xbox pad,
# a relative mouse and the two rear grips as A and X.
var force_desktop := OS.get_cmdline_user_args().has("steam-controller")
var standard := OS.get_cmdline_user_args().has("standard-input")
var desktop := false
var next_scan := 0
var gamepad_profile := OS.get_cmdline_user_args().has("steam-input")
var playstation := false
var device := -1
var enabled := false

# Steam Virtual Gamepad alone does not identify the physical controller.
static func original_connected(devices: PackedStringArray) -> bool:
    for id in devices:
        if id.get_slice(".",0) in ["0005:28DE:1106","0005:28DE:1105","0003:28DE:1102","0003:28DE:1142"]:
            return true
    return false

func refresh() -> void:
    var now := Time.get_ticks_msec()
    if now<next_scan: return
    next_scan = now+1000
    var detected := false
    if not standard and not gamepad_profile and not force_desktop and OS.get_name()=="Linux":
        detected = original_connected(DirAccess.get_directories_at("/sys/bus/hid/devices"))
    desktop = not standard and not gamepad_profile and (force_desktop or detected)
    enabled = desktop or (gamepad_profile and not standard)

func select(pads: Array[int]) -> void:
    if device in pads: return
    device = -1
    for id in pads:
        var name := Input.get_joy_name(id).to_lower().replace(" ","")
        if name.contains("steamcontroller") or name=="steamvirtualgamepad":
            device = id
            break
    if device<0 and not pads.is_empty(): device = pads[0]
    var pad_name := Input.get_joy_name(device).to_lower() if device>=0 else ""
    playstation = pad_name.contains("ps5") or pad_name.contains("ps4") or pad_name.contains("dualsense") or pad_name.contains("dualshock")

func observe(event: InputEvent) -> void:
    if not (event is InputEventJoypadButton or event is InputEventJoypadMotion): return
    if event is InputEventJoypadMotion and absf(event.axis_value)<0.25: return
    if event.device!=device:
        select([event.device])

func jump_button(button: int) -> bool:
    return button==JOY_BUTTON_LEFT_SHOULDER or (enabled and button in [JOY_BUTTON_A,JOY_BUTTON_PADDLE2])

func dash_button(button: int) -> bool:
    return button==JOY_BUTTON_RIGHT_SHOULDER or (enabled and button in [JOY_BUTTON_X,JOY_BUTTON_PADDLE1])

func jump_held() -> bool:
    if device<0: return false
    return Input.is_joy_button_pressed(device,JOY_BUTTON_LEFT_SHOULDER) or (enabled and (
        Input.is_joy_button_pressed(device,JOY_BUTTON_A) or Input.is_joy_button_pressed(device,JOY_BUTTON_PADDLE2)))

# Steam's desktop layout emits keyboard and mouse events instead of pad events.
func digital_move() -> Vector3:
    var dx := int(Input.is_key_pressed(KEY_RIGHT))-int(Input.is_key_pressed(KEY_LEFT))
    var dz := int(Input.is_key_pressed(KEY_DOWN))-int(Input.is_key_pressed(KEY_UP))
    return Vector3(dx,0,dz).limit_length()

func desktop_button(event: InputEvent) -> int:
    if not desktop or not event.is_pressed() or event.is_echo(): return -1
    if event is InputEventKey:
        # Steam desktop sends keyboard modifiers for the physical bumpers.
        var code: int = event.physical_keycode if event.physical_keycode else event.keycode
        match code:
            KEY_CTRL: return JOY_BUTTON_LEFT_SHOULDER
            KEY_ALT: return JOY_BUTTON_RIGHT_SHOULDER
            KEY_ENTER: return JOY_BUTTON_RIGHT_SHOULDER
            KEY_PAGEUP: return JOY_BUTTON_START
            KEY_PAGEDOWN: return JOY_BUTTON_Y
    if event is InputEventMouseButton:
        match event.button_index:
            MOUSE_BUTTON_XBUTTON1: return JOY_BUTTON_LEFT_SHOULDER
            MOUSE_BUTTON_XBUTTON2: return JOY_BUTTON_RIGHT_SHOULDER
    return -1
