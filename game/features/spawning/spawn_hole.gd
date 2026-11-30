extends RefCounted
## Procedural broken-floor hole: narrow jagged concrete rim fading into the floor, a deep inner wall
## that falls into black, loose chunks and bent rebar. The floor mesh sits at y=0, so the depth is faked:
## the black pit is shifted toward the camera (+Z), which shows a wide lit wall on the far side and a
## thin one on the near side. A solid core of BLOCK_RADIUS stops walking into the centre.

const RIM_OUTER := 1.05
const FRINGE_OUTER := 1.3 # soft dust ring that fades the rim into the floor
const PIT_SCALE := 0.5 # the black pit's size against the hole edge
const PIT_SHIFT := 0.24 # metres the pit sits toward the camera
const WALL_RINGS := 4
const HOLE_RADIUS := 0.8
const SEGMENTS := 28
const RIM_Y := 0.012
const DEPTH_Y := 0.022
const WALL_Y := 0.026
const BLOCK_RADIUS := 0.5 # metres from the centre that players cannot enter
const BLOCK_HEIGHT := 1.0


static func build(root: Node3D, seed_value: int = 7) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var edge := _edge_radii(rng)
	_add(root, "Rim", _ring_mesh(edge), _concrete_material(rng), RIM_Y)
	_add(root, "Fringe", _fringe_mesh(edge), _fringe_material(), RIM_Y - 0.004)
	_add(root, "Depth", _depth_mesh(edge), _depth_material(), DEPTH_Y)
	_add(root, "Wall", _wall_mesh(edge), _depth_material(), WALL_Y)
	_add(root, "Chunks", _chunks_mesh(rng, edge), _chunk_material(), 0.0)
	_add(root, "Rebar", _rebar_mesh(rng, edge), _rebar_material(), 0.0)
	_add_block(root)


# Invisible solid under the hole centre: the depth disc is the only thing drawn there.
static func _add_block(root: Node3D) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = BLOCK_RADIUS
	shape.height = BLOCK_HEIGHT
	var collider := CollisionShape3D.new()
	collider.name = "Shape"
	collider.shape = shape
	collider.position.y = BLOCK_HEIGHT * 0.5
	var body := StaticBody3D.new()
	body.name = "Block"
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_child(collider)
	root.add_child(body)


static func _edge_radii(rng: RandomNumberGenerator) -> Array[float]:
	var radii: Array[float] = []
	for index in SEGMENTS:
		radii.append(HOLE_RADIUS * rng.randf_range(0.72, 1.12))
	return radii


static func _point(index: int, radius: float, y: float) -> Vector3:
	var angle := TAU * float(index % SEGMENTS) / float(SEGMENTS)
	return Vector3(cos(angle) * radius, y, sin(angle) * radius)


static func _ring_mesh(edge: Array[float]) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for index in SEGMENTS:
		var outer_a := _point(index, _rim_radius(index), 0.0)
		var outer_b := _point(index + 1, _rim_radius(index + 1), 0.0)
		var inner_a := _point(index, edge[index], 0.0)
		var inner_b := _point(index + 1, edge[(index + 1) % SEGMENTS], 0.0)
		for vertex: Vector3 in [outer_a, inner_a, inner_b, outer_a, inner_b, outer_b]:
			tool.set_uv(Vector2(vertex.x, vertex.z) * 0.35 + Vector2(0.5, 0.5))
			tool.add_vertex(vertex)
	return tool.commit()


static func _depth_mesh(edge: Array[float]) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for index in SEGMENTS:
		# Pure black everywhere: a dim edge colour turns grey under Forward+, which reads vertex colours as
		# linear and lifts them when converting to sRGB (it stayed dark on gl_compatibility).
		var centre_color := Color(0.0, 0.0, 0.0, 1.0)
		var edge_color := Color(0.0, 0.0, 0.0, 1.0)
		tool.set_color(centre_color)
		tool.add_vertex(Vector3(0.0, 0.0, PIT_SHIFT))
		tool.set_color(edge_color)
		tool.add_vertex(_pit_point(index + 1, edge))
		tool.set_color(edge_color)
		tool.add_vertex(_pit_point(index, edge))
	return tool.commit()


## Inner concrete wall of the cut through the slab, from the hole edge to the shifted pit edge. Lit where it
## faces the camera (the far, -Z side), dark on the near side, and fading to black with depth in WALL_RINGS steps.
static func _wall_mesh(edge: Array[float]) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for index in SEGMENTS:
		for ring in WALL_RINGS:
			var near := float(ring) / WALL_RINGS
			var far := float(ring + 1) / WALL_RINGS
			var a0 := _wall_point(index, edge, near)
			var b0 := _wall_point(index + 1, edge, near)
			var a1 := _wall_point(index, edge, far)
			var b1 := _wall_point(index + 1, edge, far)
			for corner: Array in [[a0, index, near], [b0, index + 1, near], [a1, index, far], [b0, index + 1, near], [b1, index + 1, far], [a1, index, far]]:
				tool.set_color(_wall_color(corner[1], corner[2]))
				tool.add_vertex(corner[0])
	return tool.commit()


static func _pit_point(index: int, edge: Array[float]) -> Vector3:
	return _point(index, edge[index % SEGMENTS] * PIT_SCALE, 0.0) + Vector3(0.0, 0.0, PIT_SHIFT)


static func _wall_point(index: int, edge: Array[float], depth: float) -> Vector3:
	return _point(index, edge[index % SEGMENTS], 0.0).lerp(_pit_point(index, edge), depth)


## depth 0 is the cut edge (concrete grey), 1 is the pit (black); the steep falloff keeps the wall's lower half murky.
static func _wall_color(index: int, depth: float) -> Color:
	var angle := TAU * float(index % SEGMENTS) / float(SEGMENTS)
	var lit := 0.5 - 0.5 * sin(angle) # 1 on the -Z side, 0 on the +Z side
	return Color(0.3, 0.28, 0.26) * lerpf(0.25, 1.0, lit) * pow(1.0 - depth, 1.8)


## Dust ring outside the rim: the same concrete grey, alpha 1 at the rim and 0 at FRINGE_OUTER, so the edge is not a hard line.
static func _fringe_mesh(edge: Array[float]) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for index in SEGMENTS:
		var inner_a := _point(index, _rim_radius(index), 0.0)
		var inner_b := _point(index + 1, _rim_radius(index + 1), 0.0)
		var outer_a := _point(index, FRINGE_OUTER * (0.9 + 0.1 * sin(index * 3.7)), 0.0)
		var outer_b := _point(index + 1, FRINGE_OUTER * (0.9 + 0.1 * sin((index + 1) * 3.7)), 0.0)
		for corner: Array in [[inner_a, 0.7], [outer_a, 0.0], [outer_b, 0.0], [inner_a, 0.7], [outer_b, 0.0], [inner_b, 0.7]]:
			tool.set_color(Color(0.16, 0.15, 0.14, corner[1]))
			tool.add_vertex(corner[0])
	return tool.commit()


static func _rim_radius(index: int) -> float:
	return RIM_OUTER * (0.92 + 0.08 * sin(index * 2.3))


static func _chunks_mesh(rng: RandomNumberGenerator, edge: Array[float]) -> ArrayMesh:
	var combined := SurfaceTool.new()
	combined.begin(Mesh.PRIMITIVE_TRIANGLES)
	for chunk in 16:
		var box := BoxMesh.new()
		var width := rng.randf_range(0.14, 0.38)
		box.size = Vector3(width, rng.randf_range(0.06, 0.16), rng.randf_range(0.12, 0.3))
		var index := rng.randi_range(0, SEGMENTS - 1)
		var radius := edge[index] + rng.randf_range(0.02, RIM_OUTER - HOLE_RADIUS + 0.1)
		var basis := Basis.from_euler(Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(0.0, TAU), rng.randf_range(-0.35, 0.35)))
		var spot := _point(index, radius, box.size.y * 0.4)
		combined.append_from(box, 0, Transform3D(basis, spot))
	combined.generate_normals()
	return combined.commit()


static func _rebar_mesh(rng: RandomNumberGenerator, edge: Array[float]) -> ArrayMesh:
	var combined := SurfaceTool.new()
	combined.begin(Mesh.PRIMITIVE_TRIANGLES)
	for bar in 5:
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.012
		cylinder.bottom_radius = 0.012
		cylinder.height = rng.randf_range(0.35, 0.7)
		cylinder.radial_segments = 5
		cylinder.rings = 1
		var index := rng.randi_range(0, SEGMENTS - 1)
		var lean := Basis.from_euler(Vector3(rng.randf_range(0.6, 1.1), rng.randf_range(0.0, TAU), 0.0))
		combined.append_from(cylinder, 0, Transform3D(lean, _point(index, edge[index] + 0.05, cylinder.height * 0.3)))
	combined.generate_normals()
	return combined.commit()


static func _add(root: Node3D, node_name: String, mesh: Mesh, material: Material, y: float) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position.y = y
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(instance)


static func _concrete_material(rng: RandomNumberGenerator) -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.09
	var image := noise.get_image(64, 64)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.66, 0.64, 0.6)
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.roughness = 0.95
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


static func _depth_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


static func _fringe_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


static func _chunk_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.38, 0.37, 0.35)
	material.roughness = 1.0
	return material


static func _rebar_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.32, 0.17, 0.1)
	material.metallic = 0.5
	material.roughness = 0.7
	return material
