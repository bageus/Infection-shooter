extends RefCounted
## Procedural broken-floor hole: concrete rim fading into the floor, loose chunks and bent rebar around a pit.
## The floor mesh is a flat plane, so the pit is ray-marched in a shader: every fragment of the hole disc follows
## the camera ray down through a slab SLAB_DEPTH thick and shades the cut concrete it hits. Walls therefore shift
## with the view (a wide lit far wall, nothing on the near side) and fall into black, like a real hole.
## A solid core of BLOCK_RADIUS stops walking into the centre.

const RIM_OUTER := 1.05
const FRINGE_OUTER := 1.3 # soft dust ring that fades the rim into the floor
const SLAB_DEPTH := 0.8 # metres of concrete the pit cuts through
const HOLE_RADIUS := 0.75
const SEGMENTS := 28
const RIM_Y := 0.012
const DEPTH_Y := 0.022
const BLOCK_RADIUS := 0.5 # metres from the centre that players cannot enter
const BLOCK_HEIGHT := 1.0


static func build(root: Node3D, seed_value: int = 7) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var phase := Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
	var edge := _edge_radii(phase)
	_add(root, "Rim", _ring_mesh(edge), _concrete_material(rng), RIM_Y)
	_add(root, "Fringe", _fringe_mesh(edge), _fringe_material(), RIM_Y - 0.004)
	var disc := PlaneMesh.new()
	disc.size = Vector2.ONE * RIM_OUTER * 2.0
	_add(root, "Pit", disc, _pit_material(phase), DEPTH_Y)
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


## The cut outline as a smooth function of angle; the pit shader evaluates the same sum of sines.
static func _edge_at(angle: float, phase: Vector3) -> float:
	return HOLE_RADIUS * (1.0 + 0.1 * sin(3.0 * angle + phase.x) + 0.07 * sin(5.0 * angle + phase.y) + 0.04 * sin(9.0 * angle + phase.z))


static func _edge_radii(phase: Vector3) -> Array[float]:
	var radii: Array[float] = []
	for index in SEGMENTS:
		radii.append(_edge_at(TAU * float(index) / float(SEGMENTS), phase))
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


## Dust ring outside the rim: the same concrete grey, alpha 1 at the rim and 0 at FRINGE_OUTER, so the edge is not a hard line.
static func _fringe_mesh(_edge: Array[float]) -> ArrayMesh:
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


const PIT_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 phase;
uniform float radius;
uniform float slab;
varying vec3 lpos;
varying vec3 cam;
void vertex() {
	lpos = VERTEX;
	cam = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
}
float edge_at(float a) {
	return radius * (1.0 + 0.1 * sin(3.0 * a + phase.x) + 0.07 * sin(5.0 * a + phase.y) + 0.04 * sin(9.0 * a + phase.z));
}
bool solid(vec3 p) {
	return length(p.xz) > edge_at(atan(p.z, p.x));
}
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}
void fragment() {
	if (solid(lpos)) {
		discard;
	}
	vec3 dir = normalize(vec3(lpos.x, 0.0, lpos.z) - cam);
	float reach = slab / max(-dir.y, 0.05);
	float lo = 0.0;
	float hi = reach;
	bool hit = false;
	for (int i = 0; i < 28; i++) {
		float s = reach * float(i + 1) / 28.0;
		if (solid(vec3(lpos.x, 0.0, lpos.z) + dir * s)) {
			hit = true;
			hi = s;
			break;
		}
		lo = s;
	}
	vec3 colour = vec3(0.004);
	if (hit) {
		for (int j = 0; j < 6; j++) {
			float mid = 0.5 * (lo + hi);
			if (solid(vec3(lpos.x, 0.0, lpos.z) + dir * mid)) {
				hi = mid;
			} else {
				lo = mid;
			}
		}
		vec3 p = vec3(lpos.x, 0.0, lpos.z) + dir * hi;
		float depth = clamp(-p.y / slab, 0.0, 1.0);
		vec3 n = -normalize(vec3(p.x, 0.0, p.z));
		float lit = clamp(dot(n, normalize(vec3(-0.25, 0.6, 0.75))), 0.0, 1.0);
		float angle = atan(p.z, p.x);
		float grain = hash(vec2(floor(angle * 16.0), floor(p.y * 14.0)));
		float strata = 0.8 + 0.4 * grain;
		float fade = exp(-depth * 1.7);
		colour = vec3(0.4, 0.37, 0.33) * strata * (0.45 + 0.8 * lit) * fade;
		colour += vec3(0.28, 0.26, 0.22) * smoothstep(0.1, 0.0, depth) * 0.5;
	}
	ALBEDO = colour;
}
"""


static func _pit_material(phase: Vector3) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = PIT_SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("phase", phase)
	material.set_shader_parameter("radius", HOLE_RADIUS)
	material.set_shader_parameter("slab", SLAB_DEPTH)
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
