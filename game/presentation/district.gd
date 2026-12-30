extends "res://presentation/foundry_yard.gd"

const NAMES := ["ЛИТЕЙНАЯ","СКЛАД","ТУРБИНЫ","СТАНЦИЯ","ПРЕСС","ПОДСТАНЦИЯ"]
const TINT := ["ff8842","ffce58","55edc4","6bc7ff","ff7084","c692ff"]
var layout: Dictionary
var decks := {}
var ramps := {}
var checkpoint := Vector3.ZERO
var step: float
var boosters: Array[Vector3] = []

func build_map(arena,sim: GarageSim,plan: Dictionary) -> void:
    layout = plan
    limit = sim.yard_limit()
    pads = plan.pads
    destination = plan.centers[plan.exit]
    step = plan.step
    var half: float = plan.half
    var parts := [[Vector3(0,-29,0),Vector3(900,1,900),"a64320"]]
    for side in [-1,1]:
        for axis in [Vector3.RIGHT,Vector3.BACK]:
            for j in range(-90,91,9):
                var height: int = 18+posmod(j*23+plan.exit*11+side*7,33)
                var base: Vector3 = axis*side*88+Vector3(axis.z,0,axis.x)*j
                parts.append([base+Vector3.UP*(height/2.0-29),Vector3(8,height,8),"46323a"])
                parts.append([base+Vector3.UP*(height-31),Vector3(8.2,0.65,8.2),"ff803b"])
    for i in plan.centers.size():
        var c: Vector3 = plan.centers[i]
        decks[Vector2i(c.x,c.z)] = i
        var kind: int = plan.kinds[i]
        var color: String = TINT[kind]
        var size := Vector3(half*2,1,half*2)
        arena.block(self,c-Vector3.UP*0.5,size)
        parts.append([c-Vector3.UP*0.5,size,"293f51" if c.y>=0 else "453941"])
        parts.append([c-Vector3.UP*1.25,Vector3(15.7,0.5,15.7),color])
        parts.append([c-Vector3.UP*15,Vector3(11,28,11),"202837"])
        for axis in [Vector3.RIGHT,Vector3.BACK]:
            var along := Vector3(axis.z,0,axis.x)
            for j in range(-6,7,3):
                parts.append([c+axis*j+Vector3.UP*0.01,along*15.8+Vector3(0.03,0.02,0.03),"587083"])
            for side in [-1,1]:
                for j in [-6,6]:
                    parts.append([c+axis*side*7.7+along*j+Vector3.UP*0.035,along*3.6+Vector3(0.24,0.04,0.24),color])
        # Industry silhouettes outside the walkable corners leave every connection open.
        var base := c+Vector3(9.6,0,9.6)
        var h: float = [10,3,6,9,5,12][kind]
        arena.block(self,base+Vector3.UP*(h-26)/2,Vector3(2.6,h+26,2.6))
        parts.append([base+Vector3.UP*(h-26)/2,Vector3(2.6,h+26,2.6),"202c39"])
        for y in [0,h-1,h]:
            parts.append([base+Vector3.UP*y,Vector3(2.9,0.4,2.9),color])
        if kind==0 or kind==5:
            for j in [-1,1]:
                parts.append([base+Vector3(j*0.7,h+1,0),Vector3(0.65,3,0.65),"475464"])
        if kind==1 or kind==4:
            for j in 3:
                parts.append([base+Vector3(0,h+j*0.8,0),Vector3(2.4,0.65,2.4),color])
        if kind==3:
            parts.append([base+Vector3(-3,h,0),Vector3(9,0.7,1),color])
            parts.append([base+Vector3(-7,h-1.6,0),Vector3(0.2,3,0.2),"212835"])
        if kind==2 and i!=0 and i!=plan.exit:
            boosters.append(c)
            parts.append([c+Vector3.UP*0.06,Vector3(4,0.05,4),"14262f"])
            for j in [-1,0,1]:
                parts.append([c+Vector3(0,0.1,j),Vector3(3-abs(j),0.04,0.38),color])
        if i==plan.exit:
            var sign := Label3D.new()
            sign.position = c+Vector3.UP*5
            sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
            sign.text = "ЭВАКУАЦИЯ"
            sign.modulate = Color("7affc9")
            sign.font_size = 66
            sign.pixel_size = 0.025
            sign.outline_size = 12
            add_child(sign)
    var bridges := {}
    for i in range(0,plan.links.size(),2):
        var a: Vector3 = plan.centers[plan.links[i]]
        var b: Vector3 = plan.centers[plan.links[i+1]]
        var dir := (b-a).slide(Vector3.UP).normalized()
        var start := a+dir*half
        var delta := b-dir*half-start
        var across := delta.cross(Vector3.UP).normalized()
        var basis := Basis(across,across.cross(delta).normalized(),-delta.normalized())
        var center := start+delta/2
        ramps[Vector2i(center.x,center.z)] = Vector3(dir.x*delta.y/(step-2*half),center.y,dir.z*delta.y/(step-2*half))
        var size := Vector3(plan.width,0.45,delta.length())
        var origin := center-basis.y*0.225
        arena.block(self,origin,size)
        get_child(-1).basis = basis
        if bridges.has(size.z):
            arena.place(self,bridges[size.z])
            get_child(-1).transform = Transform3D(basis,origin)
            continue
        var pieces := [[Vector3.ZERO,size,"465669"]]
        for side in [-1,1]:
            pieces.append([Vector3(side*(plan.width/2-0.18),0.24,0),Vector3(0.26,0.03,size.z),"ffb12d"])
        for j in range(-4,5,2):
            pieces.append([Vector3(0,0.24,j),Vector3(plan.width-1,0.03,0.1),"829aa9"])
        bridges[size.z] = arena.model(pieces)
        arena.place(self,bridges[size.z])
        get_child(-1).transform = Transform3D(basis,origin)
    for pad in pads:
        var center := Vector3(pad.x,elevation(pad.y,pad.x)+0.05,pad.y)
        parts.append([center,Vector3(3,0.05,2),"131f26"])
        for j in [-1,1]:
            parts.append([center+Vector3(0,0.04,j*0.8),Vector3(2.8,0.03,0.12),"ff6749"])
    arena.place(self,arena.model(parts))
    warning = arena.fight.ring(Color("ffce40"),self)
    warning.hide()

func key_at(x: float,z: float) -> Vector2i:
    var p := Vector2(x,z)
    var center := p.snapped(Vector2.ONE*step)
    var d := p-center
    if absf(d.x)>layout.half: center.x += signf(d.x)*step/2
    if absf(d.y)>layout.half: center.y += signf(d.y)*step/2
    return Vector2i(center)

func elevation(z: float,x := 0.0) -> float:
    var key := key_at(x,z)
    if decks.has(key): return layout.centers[decks[key]].y
    if not ramps.has(key): return -15.
    if absf(x-key.x)>layout.width/2 and key.x%int(step)==0: return -15.
    if absf(z-key.y)>layout.width/2 and key.y%int(step)==0: return -15.
    var r: Vector3 = ramps[key]
    return r.y+(x-key.x)*r.x+(z-key.y)*r.z

func tilt(point: Vector3) -> Vector3:
    var r: Vector3 = ramps.get(key_at(point.x,point.z),Vector3.ZERO)
    return Vector3(-atan(r.z),0,atan(r.x))

func sector(z: float,x := 0.0) -> String:
    var key := key_at(x,z)
    if decks.has(key): return NAMES[layout.kinds[decks[key]]]
    return "МОСТ" if ramps.has(key) else "ПРОПАСТЬ"

func launch(hero) -> void:
    if hero.position.y < -11:
        hero.restart()
        hero.position = checkpoint+Vector3.UP*0.3
        hero.reset_physics_interpolation()
        return
    if not hero.is_on_floor(): return
    var key := key_at(hero.position.x,hero.position.z)
    if decks.has(key):
        checkpoint = layout.centers[decks[key]]+Vector3.RIGHT*2.8
    for c in boosters:
        if hero.position.distance_squared_to(c)<4 and hero.velocity.y<=0:
            hero.dash_left = 0
            hero.velocity.y = 25
            hero.velocity += hero.facing*6

func draw_map(radar: Control, factor: float) -> void:
    for key in ramps:
        var center := Vector2(key)*factor
        var along := Vector2.RIGHT if key.x%int(step) else Vector2.DOWN
        radar.draw_line(center-along*step*factor/2,center+along*step*factor/2,Color("98a9af"),layout.width*factor)
    for key in decks:
        var i: int = decks[key]
        var pos := Vector2(key)*factor
        var size: Vector2 = Vector2.ONE*layout.half*factor
        radar.draw_rect(Rect2(pos-size,2*size),Color(TINT[layout.kinds[i]],0.56))
        if i==layout.exit: radar.draw_arc(pos,8,0,TAU,20,Color("6bffc7"),2)
