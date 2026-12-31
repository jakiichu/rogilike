extends Node

# The guest sends controls only. Epochs isolate delayed packets from previous rounds.
signal started
signal received(frame: Dictionary)
signal stopped
signal craft_requested(revision: int, site: int, choice: int, target: int)
signal upgrade_requested(serial: int, choice: int)
const PORT := 24680
var hosting := false
var active := false
var guest := 0
var epoch := 0
const SnapshotStats = preload("res://infrastructure/snapshot_stats.gd")
var stats := SnapshotStats.new()
var status := ""
var remote_move := Vector3.ZERO
var remote_slide := false
var remote_hop := false
var remote_lateral := 0.0
var remote_turn := 0.0
var buttons := 0
var last_input := 0

func open(host: bool, address: String, port: int) -> void:
    hosting = host
    var peer := ENetMultiplayerPeer.new()
    var error := peer.create_server(port,1) if host else peer.create_client(address,port)
    if error != OK:
        status = "Ошибка подключения   "+error_string(error)
        push_error(status)
        return
    if host:
        status = "Ждём напарника   •   UDP %d" % port
        multiplayer.peer_connected.connect(func(id):
            guest = id
            restart())
        multiplayer.peer_disconnected.connect(func(id):
            if id == guest:
                guest = 0
                stop("Напарник вышел. Ждём подключения…"))
    else:
        status = "Подключение к %s:%d" % [address,port]
        multiplayer.connection_failed.connect(func(): stop("Не удалось подключиться. Проверь адрес и порт."))
        multiplayer.server_disconnected.connect(func(): stop("Ведущий отключился"))
    multiplayer.multiplayer_peer = peer

func stop(reason: String) -> void:
    active = false
    status = reason
    stopped.emit()

func restart() -> void:
    if hosting and guest:
        begin.rpc(epoch+1)

@rpc("authority","call_local","reliable")
func begin(round_id: int) -> void:
    epoch = round_id
    stats = SnapshotStats.new()
    active = true
    remote_move = Vector3.ZERO
    remote_slide = false
    remote_hop = false
    remote_lateral = 0
    remote_turn = 0
    buttons = 0
    status = "Ведущий" if hosting else "Напарник"
    started.emit()

func submit(move: Vector3, slide: bool, hop: bool, lateral: float, turn: float, taps: int) -> void:
    controls.rpc_id(1,epoch,move,slide,hop,lateral,turn)
    if taps: action.rpc_id(1,epoch,taps)

@rpc("any_peer","call_remote","unreliable_ordered",1)
func controls(round_id: int, move: Vector3, slide: bool, hop: bool, lateral: float, turn: float) -> void:
    if not hosting or multiplayer.get_remote_sender_id()!=guest or round_id!=epoch: return
    if not move.is_finite() or not is_finite(lateral) or not is_finite(turn): return
    remote_move = Vector3(move.x,0,move.z).limit_length()
    remote_slide = slide
    remote_hop = hop
    remote_lateral = clampf(lateral,-1,1)
    remote_turn = clampf(turn,-PI,PI)
    last_input = Time.get_ticks_msec()

@rpc("any_peer","call_remote","reliable")
func action(round_id: int, taps: int) -> void:
    if hosting and multiplayer.get_remote_sender_id()==guest and round_id==epoch:
        buttons |= taps & 7

# Keep the 16-robot wave below the ENet MTU. Only the guest needs its own
# full stat sheet, but both rank sets are useful for inspecting the team.
const FIELDS := ["power","vitality","dash","spent","max_hp","cooldown","radius","revision"]

func publish(frame: Dictionary) -> void:
    var packet := frame.duplicate()
    var progress := PackedFloat32Array([frame.level,frame.xp,frame.threshold])
    for key in ["perks","other_perks"]:
        for field in FIELDS: progress.append(frame[key][field])
        packet.erase(key)
    for key in ["level","xp","threshold"]: packet.erase(key)
    # Append both ranges without shifting the original stat fields.
    progress.append(frame.perks.reach)
    progress.append(frame.other_perks.reach)
    packet.erase("reach")
    packet.p = progress
    packet.erase("splash")
    packet.s = frame.perks.slots + frame.other_perks.slots
    if frame.ended: result.rpc_id(guest,epoch,packet)
    else: snapshot.rpc_id(guest,epoch,packet)

func unpack(frame: Dictionary) -> void:
    var data: PackedFloat32Array = frame.p
    frame.erase("p")
    frame.level = int(data[0])
    frame.xp = int(data[1])
    frame.threshold = int(data[2])
    var i := 3
    for key in ["perks","other_perks"]:
        var perks := {}
        for field in FIELDS:
            if field in ["cooldown","radius"]: perks[field] = data[i]
            else: perks[field] = int(data[i])
            i += 1
        perks.slots = frame.s.slice(0,14) if key=="perks" else frame.s.slice(14)
        frame[key] = perks
    frame.erase("s")
    if data.size()>=i+2:
        frame.perks.reach = data[i]
        frame.other_perks.reach = data[i+1]
    frame.reach = frame.other_perks.get("reach",3.2)
    frame.splash = frame.other_perks.radius

@rpc("authority","call_remote","unreliable_ordered",2)
func snapshot(round_id: int, frame: Dictionary) -> void:
    if active and round_id==epoch:
        unpack(frame)
        stats.record(frame.id)
        received.emit(frame)

@rpc("authority","call_remote","reliable")
func result(round_id: int, frame: Dictionary) -> void:
    snapshot(round_id,frame)

@rpc("any_peer","call_remote","reliable")
func upgrade(round_id: int, serial: int, choice: int) -> void:
    if hosting and active and multiplayer.get_remote_sender_id()==guest and round_id==epoch:
        if serial>=0 and serial<1000 and choice>=0 and choice<3:
            upgrade_requested.emit(serial,choice)

@rpc("any_peer","call_remote","reliable")
func craft(round_id: int, revision: int, site: int, choice: int, target: int) -> void:
    if hosting and active and multiplayer.get_remote_sender_id()==guest and round_id==epoch:
        if revision>=0 and revision<2147483647 and site in range(1,8) and choice in range(3) and target in range(4):
            craft_requested.emit(revision,site,choice,target)
