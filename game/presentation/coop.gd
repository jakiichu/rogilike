extends Node

const Runner = preload("res://infrastructure/runner.gd")
const Lan = preload("res://infrastructure/lan.gd")
const GoblinVisual = preload("res://presentation/goblin_visual.gd")
var lan := Lan.new()
var playback := preload("res://presentation/snapshot_buffer.gd").new()
var latest := {}
var mate := Runner.new()
var mate_arms: Node3D
var tag := Label3D.new()
var arena
var mate_slam := Vector2.ZERO
var local_hp := 100
var other_hp := 100
var frame_id := 0

func setup(scene, args: PackedStringArray) -> void:
    arena = scene
    lan.name = "Lan"
    add_child(lan)
    arena.decks.add_child(mate)
    var mate_visual = GoblinVisual.new()
    mate_visual.body = mate
    mate.visual.add_child(mate_visual)
    mate_arms = Node3D.new()
    mate_visual.hold(mate_arms)
    arena.place(mate_arms,arena.held.ratchet)
    tag.position.y = 2.45
    tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    tag.modulate = Color("60ffed")
    tag.outline_size = 8
    tag.font_size = 46
    mate.add_child(tag)
    mate.impact.connect(func(radius,damage): mate_slam = Vector2(radius,damage))
    lan.craft_requested.connect(func(revision,site,choice,target):
        if not arena.fight.finished: arena.fight.sim.craft(1,revision,site,choice,target))
    lan.upgrade_requested.connect(func(serial,choice):
        if not arena.fight.finished: arena.fight.sim.choose(1,serial,choice))
    lan.started.connect(start)
    lan.received.connect(receive)
    lan.stopped.connect(waiting)
    arena.training = false
    arena.playing = true
    waiting()
    var host := args[0]=="host"
    var index := 1 if host else 2
    var port := int(args[index]) if args.size()>index else Lan.PORT
    if port<1 or port>65535 or (not host and args.size()<2):
        lan.status = "Укажи адрес и порт   •   join 192.168.1.10 24680"
        return
    lan.open(host,"" if host else args[1],port)

func waiting() -> void:
    arena.reset()
    mate.hide()
    arena.fight.finished = true
    arena.fight.banner.text = "Ожидание соединения"

func start() -> void:
    arena.reset()
    mate.restart()
    mate.show()
    mate_slam = Vector2.ZERO
    frame_id = 0
    playback.clear()
    latest = {}
    local_hp = 100
    other_hp = 100
    arena.hero.position.x = -1.5 if lan.hosting else 1.5
    mate.position.x = -arena.hero.position.x
    arena.hero.reset_physics_interpolation()
    mate.reset_physics_interpolation()
    if lan.hosting: arena.fight.sim.start_duo()

func tick(dt: float, move: Vector3, slide: bool, hop: bool, lateral: float, turn: float) -> void:
    var hero: Runner = arena.hero
    if not lan.hosting:
        var taps := int(hero.jump_buffer>0) | (int(hero.wants_dash)<<1) | (int(hero.wants_slam)<<2)
        lan.submit(move,slide,hop,lateral,turn,taps)
        hero.jump_buffer = 0
        hero.wants_dash = false
        hero.wants_slam = false
        # The guest and camera use the newest pose, independent of remote playback.
        if not latest.is_empty():
            apply_pose(hero,latest.guest)
            latest = {}
        var sample := playback.sample()
        if not sample.is_empty():
            apply_pose(mate,sample.host)
            display(sample)
        return
    mate_slam = Vector2.ZERO
    if local_hp>0:
        hero.simulate(dt,move,slide,hop,lateral,turn)
    else: freeze(hero,dt)
    if other_hp>0:
        if lan.buttons&1: mate.jump()
        mate.wants_dash = bool(lan.buttons&2)
        mate.wants_slam = bool(lan.buttons&4)
        if Time.get_ticks_msec()-lan.last_input>250:
            mate.simulate(dt,Vector3.ZERO)
        else:
            mate.simulate(dt,lan.remote_move,lan.remote_slide,lan.remote_hop,lan.remote_lateral,lan.remote_turn)
    else: freeze(mate,dt)
    lan.buttons = 0
    lan.remote_turn = 0
    var frame: Dictionary = arena.fight.sim.duo(hero.position,mate.position,
        Vector2(float(hero.dashed_this_tick),float(mate.dashed_this_tick)),
        Vector2(arena.impact_radius,arena.impact_damage),mate_slam)
    frame.host = pose(hero)
    frame.guest = pose(mate)
    frame_id += 1
    frame.id = frame_id
    frame.ended = (frame.hp<=0 and frame.partner_hp<=0) or (frame.complete and frame.hp>0 and frame.partner_hp>0 and exited(hero) and exited(mate))
    lan.publish(frame)
    display(frame)

func exited(body: Runner) -> bool:
    return body.is_on_floor() and body.position.distance_to(arena.fight.EXIT)<=2.0

func freeze(body: Runner, dt: float) -> void:
    body.velocity = Vector3.DOWN*minf(40,maxf(0,-body.velocity.y)+30*dt)
    body.move_and_slide()
    body.wants_dash = false
    body.wants_slam = false
    body.jump_buffer = 0
    body.slamming = false
    body.dash_left = 0
    body.dashed_this_tick = false

func pose(body: Runner) -> Array:
    return [body.position,body.rotation.y,body.velocity,body.sliding]

func apply_pose(body: Runner, data: Array) -> void:
    body.position = data[0]
    body.rotation.y = data[1]
    body.velocity = data[2]
    body.set_slide(data[3])

func receive(frame: Dictionary) -> void:
    if frame.id<=frame_id or arena.fight.finished: return
    frame_id = frame.id
    var hp: int = frame.hp
    frame.hp = frame.partner_hp
    frame.partner_hp = hp
    var perks: Dictionary = frame.perks
    frame.perks = frame.other_perks
    frame.other_perks = perks
    if frame.ended:
        playback.clear()
        apply_pose(arena.hero,frame.guest)
        apply_pose(mate,frame.host)
        display(frame)
        return
    latest = frame
    playback.push(frame)

func display(frame: Dictionary) -> void:
    var fight = arena.fight
    mate_arms.get_child(0).mesh = arena.held[fight.KINDS[frame.other_perks.slots[0]]]
    mate.dash_period = frame.other_perks.cooldown
    local_hp = frame.hp
    other_hp = frame.partner_hp
    arena.kills = frame.kills
    tag.text = "Напарник   %d ОЗ" % other_hp if other_hp else "Подними меня!"
    var hits: PackedVector3Array = frame.hits
    var first := hits.slice(0,frame.split)
    var second := hits.slice(frame.split)
    frame.hits = first if lan.hosting else second
    var origin := mate.position+Vector3.UP
    var remote: PackedVector3Array = second if lan.hosting else first
    for i in remote.size():
        var hit := remote[i]
        if i==0 and frame.other_perks.slots[0]<2:
            fight.slash(mate,hit,frame.other_perks.get("reach",3.2),false,true)
            fight.splash(hit,frame.other_perks.radius)
        else:
            fight.trace(origin,hit,frame.other_perks.radius)
        origin = hit
    fight.present(arena.hero,arena.cam.yaw,frame,true)
    fight.finished = frame.ended
    if frame.ended:
        fight.banner.text = ("Цех зачищен!" if frame.complete else "Команда погибла") + ("   •   R / Back   Повторить" if lan.hosting else "   •   Ждём ведущего")
    elif local_hp<=0 or other_hp<=0:
        fight.banner.text = ("Жди помощи" if local_hp<=0 else "Подойди к напарнику и останься рядом") + "   •   %d%%" % roundi(frame.revive*100)
    elif frame.complete:
        fight.banner.text = "Вместе в зелёное кольцо   •   %d м" % roundi(arena.hero.position.distance_to(fight.EXIT))
