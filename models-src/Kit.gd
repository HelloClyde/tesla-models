extends Spatial

# This child never replaces a factory script, mesh, material, animation or wheel.
export(String) var kind = ""
const PARTS = {"gt":"Kit1Body.mesh","touring":"Kit2Body.mesh","trail":"Kit3Body.mesh"}
const PATH = "res://Ego/ClydeY/"
func _ready():
    call_deferred("_install")

func _finished(mesh):
    if not mesh is Mesh or mesh.get_surface_count() == 0:
        return false
    for i in range(mesh.get_surface_count()):
        var m = mesh.surface_get_material(i)
        if not m is ShaderMaterial or not m.shader or not m.resource_name.begins_with("Finish_"):
            return false
    return true

func _install():
    if not is_inside_tree() or not PARTS.has(kind):
        return
    var host = get_parent()
    var trunk = host.get_node_or_null("Trunk_Spatial")
    var body = host.get_node_or_null("Body/Body")
    if not body:
        body = host.get_node_or_null("Body")
    if not body is MeshInstance or not trunk is Spatial:
        return
    var detail = load(PATH + PARTS[kind])
    var rear = load(PATH + "Kit1Wing.mesh") if kind == "gt" else null
    if not _finished(detail) or (kind == "gt" and not _finished(rear)):
        return
    var kit = MeshInstance.new()
    kit.name = "Details"
    kit.mesh = detail
    kit.layers = body.layers
    add_child(kit)
    if rear:
        var wing = MeshInstance.new()
        wing.name = "ClydeWing"
        wing.mesh = rear
        wing.layers = body.layers
        wing.translation = Vector3(1.29,-1.48,0)
        trunk.add_child(wing)
    print("ClydeY ready ", kind, " finish=bounded-v1")
