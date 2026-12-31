extends Spatial

# All inputs come from the existing visual scene. No vehicle/network APIs.
# The original model retains its behaviour and its own private materials.
export(String) var kind = ""
const MODELS = {"su27":"Vesper","bastion":"Bastion"}
const JOINTS = ["Door_LF","Door_RF","Door_LR","Door_RR","Hood","Trunk"]
const ANGLES = [-65.0,65.0,-65.0,65.0,65.0,-60.0]
const LIGHTS = {
    "Head":["Headlights","Headlights_GLOBAL"],
    "Brake":["Brake_Lights_Left","Brake_Lights_Right","Brake_Lights_GLOBAL","Brake_Lights_Left_ECE","Brake_Lights_Right_ECE","Trunk_Spatial/Brake_Lights_Center","Trunk_Spatial/Brake_Lights_Center_GLOBAL"],
    "Left":["Left_Turn_Signal","Left_Turn_Signal_GLOBAL","Left_Turn_Signal_Rear_GLOBAL","Left_Turn_Signal_Rear_ECE"],
    "Right":["Right_Turn_Signal","Right_Turn_Signal_GLOBAL","Right_Turn_Signal_Rear_GLOBAL","Right_Turn_Signal_Rear_ECE"]
}
var rig
var body
var joints = []
var lamps = {}
var clips = {}
var nodes = {}
var last = {}
var hidden_meshes = {}
var tracks = {}
var spinning = []
var previous_axes = {}
var plumes = []
var probe = ""
var phase = 0.0
var power = 0.0
var coast = 0.0
var check_time = 0.0
var jet = false
var installed = false

func _ready():
    set_process(false)
    call_deferred("_install")

func _install():
    if not is_inside_tree() or not MODELS.has(kind):
        return
    var host = get_parent()
    body = host.get_node_or_null("Body/Body")
    if not body:
        body = host.get_node_or_null("Body")
    if not body is MeshInstance or not body.mesh:
        return
    for key in JOINTS:
        var hinge = host.get_node_or_null(key + "_Spatial")
        if not hinge is Spatial:
            return
        joints.append(hinge)
    for key in LIGHTS:
        lamps[key] = []
        for path in LIGHTS[key]:
            var lamp = host.get_node_or_null(path)
            if lamp is MeshInstance:
                lamps[key].append(lamp)
        if lamps[key].empty():
            return
    if not host.has_node("Spatials/Wheel_RR_Spatial"):
        return
    var pack = load("res://Ego/ClydeY/" + MODELS[kind] + ".scn")
    if not pack is PackedScene:
        return
    rig = pack.instance()
    if not rig is Spatial:
        return
    rig.visible = false
    add_child(rig)
    if not rig.has_meta("appearance") or not rig.has_node(MODELS[kind]):
        return
    var appearance = rig.get_meta("appearance")
    if appearance.get("paint") != "fixed" or appearance.get("plate") != "disabled":
        return
    var player = rig.get_node_or_null("AnimationPlayer")
    if not player is AnimationPlayer:
        return
    player.stop()
    for key in JOINTS + ["Drive","Head","Brake","Left","Right"]:
        if not player.has_animation(key):
            return
        var a = player.get_animation(key)
        if a.get_track_count() < 1:
            return
        nodes[key] = []
        clips[key] = a
        for i in range(a.get_track_count()):
            var target = rig.get_node_or_null(a.track_get_path(i))
            if not target is Spatial or a.track_get_type(i) != Animation.TYPE_TRANSFORM:
                return
            nodes[key].append(target)
            if target.name.begins_with("Exhaust"):
                plumes.append(target)
    jet = kind == "su27"
    if jet and plumes.size() != 2:
        return
    if not _fit_to_car(host):
        return
    if not jet:
        _batch_tracks()
    _paint_layers(rig,body.layers)
    for p in host.get_property_list():
        if p.name in ["vehicle_speed","speed_mps","vehicle_speed_mps","speed","wheel_speed_mps"] and p.type in [TYPE_NIL,TYPE_REAL,TYPE_INT]:
            probe = p.name
            break
    _capture_spin()
    _drive(0.0)
    _sync()
    _mask(host)
    installed = true
    rig.visible = true
    set_process(true)
    print("ClydeY ready ",kind," finish=bounded-v1 scale=",rig.scale.x)

# Work in the factory root's local space, where +X is forward. Uniform scale
# keeps the wing sweep, wheel diameters and moving pivots in proportion.
func _fit_to_car(host):
    if not rig.has_meta("finish") or rig.get_meta("finish") != "bounded-v1" or not rig.has_meta("park_bounds"):
        return false
    var source = rig.get_meta("park_bounds")
    if typeof(source) != TYPE_AABB or source.size.x < 5.0 or source.size.x > 8.0:
        return false
    # Ignore any transient camera presentation/scale on the root itself.
    var pose = body.transform
    if body.get_parent() != host:
        if body.get_parent().get_parent() != host or not body.get_parent() is Spatial:
            return false
        pose = body.get_parent().transform * pose
    var target = pose.xform(body.get_aabb())
    if target.size.x < 4.60 or target.size.x > 4.90:
        return false
    var ground = host.get_node_or_null("Floor")
    if not ground is MeshInstance:
        return false
    var level = ground.transform.xform(ground.get_aabb()).end.y
    if abs(level) > 0.06:
        return false
    var factor = target.size.x / source.size.x
    var from = source.position + 0.5 * source.size
    var to = target.position + 0.5 * target.size
    rig.scale = Vector3.ONE * factor
    rig.translation = Vector3(to.x - from.x * factor, level + 0.001 - source.position.y * factor, to.z - from.z * factor)
    return true

func _paint_layers(part,layer):
    if part is GeometryInstance:
        part.layers = layer
    for child in part.get_children():
        _paint_layers(child,layer)

# Keep the original track paths and animation curves. Submit identical shoes on
# each side in one draw per distinct mesh, with a separate transform per shoe.
func _batch_tracks():
    var groups = {}
    for i in range(nodes.Drive.size()):
        var part = nodes.Drive[i]
        if not part.name.begins_with("Shoe_") or not part is MeshInstance or not part.mesh:
            continue
        var band = part.get_parent()
        if not groups.has(band):
            groups[band] = {}
        if not groups[band].has(part.mesh):
            groups[band][part.mesh] = []
        groups[band][part.mesh].append(i)
    for band in groups:
        for mesh in groups[band]:
            var order = groups[band][mesh]
            var batch = MultiMesh.new()
            batch.transform_format = MultiMesh.TRANSFORM_3D
            batch.mesh = mesh
            batch.instance_count = order.size()
            var draw = MultiMeshInstance.new()
            draw.multimesh = batch
            band.add_child(draw)
            for k in range(order.size()):
                var index = order[k]
                var shoe = nodes.Drive[index]
                batch.set_instance_transform(k,shoe.transform)
                tracks[index] = [batch,k]
                shoe.visible = false

func _mask(part):
    if part == self or part is Viewport or part is CollisionObject or part is Control:
        return
    # Preserve the native ground shadow, road projections, UI, marker and sensor layers.
    if part.name in ["Floor","Taillights_Projection","Headlights_Projections"] or "Marker" in part.name:
        return
    if part is MeshInstance or part is CSGMesh:
        if part.layers != 0:
            hidden_meshes[part.get_instance_id()] = [weakref(part),part.layers,part.cast_shadow]
            part.layers = 0
            part.cast_shadow = 0
    for child in part.get_children():
        _mask(child)

func _restore():
    if rig and is_instance_valid(rig):
        rig.visible = false
    for entry in hidden_meshes.values():
        var mesh = entry[0].get_ref()
        if mesh and mesh.layers == 0:
            mesh.layers = entry[1]
            mesh.cast_shadow = entry[2]
    hidden_meshes.clear()
    set_process(false)
    installed = false

func _capture_spin():
    spinning.clear()
    previous_axes.clear()
    var pivot = get_parent().get_node_or_null("Spatials/Wheel_RR_Spatial")
    if pivot:
        _watch(pivot,0)

func _watch(part,depth):
    if not part is Spatial or depth > 3:
        return
    spinning.append(part)
    previous_axes[part] = part.transform.basis.y.normalized()
    for item in part.get_children():
        _watch(item,depth+1)

func _movement(dt):
    # Rear wheel rotation avoids treating steering input as forward motion.
    var angle = 0.0
    for part in spinning:
        if not is_instance_valid(part):
            continue
        var axis = part.transform.basis.y.normalized()
        angle = max(angle,previous_axes[part].angle_to(axis))
        previous_axes[part] = axis
    var speed = 0.0
    if probe != "":
        var value = get_parent().get(probe)
        if typeof(value) in [TYPE_REAL,TYPE_INT] and abs(value) < 500.0:
            speed = abs(value)
    if angle > 0.0005 or speed > 0.05:
        coast = 0.16
    else:
        coast = max(0.0,coast-dt)
    if coast > 0.0:
        return clamp(max(speed,angle*0.345/max(dt,0.001))*0.22,0.35,1.75)
    return 0.0

func _sample(key,t):
    var a = clips[key]
    for i in range(a.get_track_count()):
        var result = a.transform_track_interpolate(i,t)
        var value = Transform(Basis(result[1]).scaled(result[2]),result[0])
        if key == "Drive" and tracks.has(i):
            tracks[i][0].set_instance_transform(tracks[i][1],value)
        else:
            nodes[key][i].transform = value

func _sync():
    for i in range(6):
        var joint = joints[i]
        var amount = joint.rotation_degrees.y if i < 4 else joint.rotation_degrees.z
        var fraction = clamp(amount/ANGLES[i],0.0,1.0)
        var key = JOINTS[i]
        if abs(last.get(key,-1.0)-fraction) > 0.0001:
            _sample(key,clips[key].length*fraction)
            last[key] = fraction
    for key in lamps:
        var on = false
        for lamp in lamps[key]:
            if is_instance_valid(lamp) and lamp.visible:
                on = true
                break
        # The vehicle already provides the blink phase. Do not blink twice.
        if last.get(key) != on:
            _sample(key,0.23 if on else 0.0)
            last[key] = on

func _drive(rate):
    _sample("Drive",phase)
    for item in plumes:
        item.visible = rate > 0.001
        if item.visible:
            item.scale *= rate

func _process(dt):
    if not installed or not is_visible_in_tree():
        return
    if not is_instance_valid(body) or not is_instance_valid(rig):
        _restore()
        return
    for joint in joints:
        if not is_instance_valid(joint):
            _restore()
            return
    # Only sweep changed wheel sockets and the known plate path periodically.
    check_time += dt
    if check_time >= 0.35:
        check_time = 0.0
        for key in ["Spatials/Wheel_LF_Spatial","Spatials/Wheel_RF_Spatial","Spatials/Wheel_LR_Spatial","Spatials/Wheel_RR_Spatial","Trunk_Spatial/Plate_EU","Trunk_Spatial/Plate_US"]:
            var part = get_parent().get_node_or_null(key)
            if part:
                _mask(part)
        if spinning.size() <= 1 or not is_instance_valid(spinning.back()):
            _capture_spin()
    _sync()
    var rate = _movement(dt)
    var before = power
    var target = clamp(rate,0.0,1.0) if jet and not last.Brake else 0.0
    power = clamp(target,power-dt*5.0,power+dt*2.0)
    if rate > 0.0 or power != before:
        phase = fposmod(phase + min(dt,0.08)*rate,clips.Drive.length)
        _drive(power)

func _exit_tree():
    if installed:
        _restore()
