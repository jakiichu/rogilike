extends StaticBody3D

# Continuous surface: two loading decks connected by an open rolling line.
const LOW := 16.0
const HIGH := 32.0
const RISE := 6.0
var destination := Vector3(0,RISE,-52)
var warning: MeshInstance3D
var limit: float
var pads: PackedVector2Array

func elevation(z: float,_x := 0.0) -> float:
    return clampf((absf(z)-LOW)/(HIGH-LOW),0,1)*RISE

func flight_height(point: Vector3) -> float:
    return elevation(point.z,point.x)+3.1

func tilt(point: Vector3) -> Vector3:
    if absf(point.z)>LOW and absf(point.z)<HIGH:
        return Vector3(-signf(point.z)*atan2(RISE,HIGH-LOW),0,0)
    return Vector3.ZERO

func draw_map(radar: Control,factor: float) -> void:
    for side in [-1,1]:
        var edge := HIGH*factor
        radar.draw_rect(Rect2(-86,-86 if side<0 else edge,172,86-edge),Color("ff88352e" if side<0 else "30dfdc2e"))

func sector(z: float,_x := 0.0) -> String:
    if absf(z)<LOW: return "ПРОКАТ"
    if absf(z)<HIGH: return "СКАТ"
    return "ПЛАВИЛЬНЯ" if z<0 else "ПОГРУЗКА"

func build(arena,sim: GarageSim) -> void:
    limit = sim.yard_limit()
    pads = sim.yard_pads()
    var parts := []
    for side in [-1,1]:
        var color := "ff9c40" if side<0 else "48e4d7"
        var center := Vector3(0,RISE-0.5,side*(HIGH+limit+4)/2)
        var size := Vector3(128,1,limit+4-HIGH)
        arena.block(self,center,size)
        parts.append([center,size,"583f3b" if side<0 else "224858"])
        var length := Vector2(HIGH-LOW,RISE).length()
        var slope := Basis(Vector3.RIGHT,-side*atan2(RISE,HIGH-LOW))
        var ramp_center := Vector3(0,RISE/2,side*(LOW+HIGH)/2)-slope.y*0.25
        var ramp_size := Vector3(128,0.5,length)
        arena.block(self,ramp_center,ramp_size)
        get_child(-1).basis = slope
        var ramp := [[Vector3.ZERO,ramp_size,"415264"]]
        for x in range(-60,61,10):
            ramp.append([Vector3(x,0.26,0),Vector3(0.13,0.02,length),color])
            for z in [-6,-3,0,3,6]:
                ramp.append([Vector3(x,0.27,z),Vector3(1.7,0.02,0.15),color])
        arena.place(self,arena.model(ramp))
        get_child(-1).transform = Transform3D(slope,ramp_center)
        for x in range(-60,61,5):
            parts.append([Vector3(x,RISE+0.01,side*46),Vector3(0.05,0.02,28),"77838a"])
            parts.append([Vector3(x,RISE+0.03,side*limit),Vector3(3,0.04,0.32),"ffc337"])
        for z in range(32,61,4):
            parts.append([Vector3(0,RISE+0.01,side*z),Vector3(120,0.02,0.05),"77838a"])
            parts.append([Vector3(0,RISE+0.03,side*z),Vector3(0.32,0.04,2),color])
        # Gantry cranes stand beyond the playable edge so the whole floor is navigable.
        for x in [-62,62]:
            for z in range(32,62,4):
                parts.append([Vector3(signi(x)*limit,RISE+0.03,side*z),Vector3(0.32,0.04,2),"ffc337"])
            for z in [36,56]:
                parts.append([Vector3(x,13,side*z),Vector3(2,26,2),"222d3a"])
                parts.append([Vector3(x,20,side*z),Vector3(2.2,2,2.2),color])
            parts.append([Vector3(x,26,side*46),Vector3(3,2,24),color])
            parts.append([Vector3(x*0.8,25,side*46),Vector3(31,1.4,2),color])
            for offset in [-1,1]:
                parts.append([Vector3(x*0.64+offset,21,side*46),Vector3(0.14,8,0.14),"1c2733"])
            parts.append([Vector3(x*0.64,17,side*46),Vector3(4,1,2),color])
        var end_z: int = side*63
        parts.append([Vector3(0,13,end_z),Vector3(38,7,2),"101824"])
        for y in [9.5,16.5]:
            parts.append([Vector3(0,y,end_z),Vector3(38,0.5,2.4),color])
        for x in [-31,-21,21,31]:
            var h := 31 if abs(x)==21 else 23
            parts.append([Vector3(x,h/2.0,end_z),Vector3(5,h,5),"182635"])
            for y in range(10,h,6):
                parts.append([Vector3(x,y,end_z),Vector3(5.5,1.3,5.5),color])
            parts.append([Vector3(x,h,end_z),Vector3(6,1,6),"101824"])
            for dx in [-1,0,1]:
                parts.append([Vector3(x+dx,14,side*60.45),Vector3(0.35,5,0.15),color])
        for x in [-25,25]:
            parts.append([Vector3(x,19,end_z),Vector3(16,2,2),"273443"])
        var sign := Label3D.new()
        sign.position = Vector3(0,13,side*61.5)
        sign.text = ("01   /   " if side<0 else "03   /   ")+sector(sign.position.z)
        sign.modulate = Color.WHITE
        sign.outline_size = 16
        sign.font_size = 88
        sign.pixel_size = 0.045
        sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        add_child(sign)
    for x in [-26,26]:
        for z in [-10,10]:
            parts.append([Vector3(x,0.035,z),Vector3(5,0.05,4),"122635"])
            for dx in [-2,2]:
                parts.append([Vector3(x+dx,0.08,z),Vector3(0.18,0.05,4),"55ffd7"])
            for step in range(-3,4):
                parts.append([Vector3(x+step*0.45,0.08,z+signi(z)*(0.8-abs(step)*0.45)),Vector3(0.48,0.06,0.5),"63ffbd"])
    for pad in pads:
        var origin := Vector3(pad.x,elevation(pad.y,pad.x)+0.04,pad.y)
        parts.append([origin,Vector3(4,0.04,2.6),"1b2832"])
        for side in [-1,1]:
            parts.append([origin+Vector3(0,0.03,side*1.1),Vector3(3.7,0.02,0.14),"ff6251"])
        for i in range(-4,5):
            parts.append([origin+Vector3(i*0.42,0.03,0),Vector3(0.18,0.02,1.6),"526575"])
    arena.place(self,arena.model(parts))
    warning = arena.fight.ring(Color("ffce40"),self)
    warning.hide()
    activate(false)

func signal_hatch(pad: Vector2, ticks: int) -> void:
    warning.visible = pad!=Vector2.ZERO
    if not warning.visible: return
    var at := Vector3(pad.x,elevation(pad.y,pad.x)+0.16,pad.y)
    if warning.position!=at:
        warning.position = at
        warning.reset_physics_interpolation()
    warning.scale = Vector3.ONE*(2.5+0.35*sin(ticks*0.35))

func activate(enabled: bool) -> void:
    visible = enabled
    collision_layer = 1 if enabled else 0

func launch(hero) -> void:
    if not hero.is_on_floor() or hero.velocity.y>0: return
    var p: Vector3 = hero.position
    if absf(absf(p.x)-26)<2.5 and absf(absf(p.z)-10)<2:
        hero.velocity.y = 24
        hero.velocity.z = signf(p.z)*20
        hero.dash_left = 0
