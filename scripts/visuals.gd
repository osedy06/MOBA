extends RefCounted
## Utilidades para crear mallas y materiales simples (placeholders hasta tener modelos de Blender).


static func mat(color: Color, emission := 0.0, transparent := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.3
	m.roughness = 0.6
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	if transparent:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


static func unshaded(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func mesh(parent: Node3D, m: Mesh, material: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi


static func box(parent: Node3D, size: Vector3, material: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return mesh(parent, b, material, pos)


static func cylinder(parent: Node3D, radius: float, height: float, material: Material, pos := Vector3.ZERO, top_radius := -1.0) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = radius
	c.top_radius = radius if top_radius < 0.0 else top_radius
	c.height = height
	return mesh(parent, c, material, pos)


static func sphere(parent: Node3D, radius: float, material: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	return mesh(parent, s, material, pos)


static func ring(parent: Node3D, radius: float, thickness: float, material: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = max(0.01, radius - thickness)
	t.outer_radius = radius
	t.rings = 48
	return mesh(parent, t, material, pos)


## Barra de vida flotante (siempre mira a la cámara).
class HpBar:
	extends Node3D
	var width := 2.0
	var fg_mesh: QuadMesh
	var fg_mat: StandardMaterial3D

	func _init(w: float, color: Color) -> void:
		width = w
		var bg_mesh := QuadMesh.new()
		bg_mesh.size = Vector2(w + 0.12, 0.32)
		var bg_mat := _bar_mat(Color(0, 0, 0, 0.75))
		bg_mat.render_priority = 1
		var bg := MeshInstance3D.new()
		bg.mesh = bg_mesh
		bg.material_override = bg_mat
		bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bg)
		fg_mesh = QuadMesh.new()
		fg_mesh.size = Vector2(w, 0.2)
		fg_mat = _bar_mat(color)
		fg_mat.render_priority = 2
		var fg := MeshInstance3D.new()
		fg.mesh = fg_mesh
		fg.material_override = fg_mat
		fg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(fg)

	func _bar_mat(c: Color) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
		m.no_depth_test = true
		return m

	func set_ratio(r: float) -> void:
		r = clamp(r, 0.0, 1.0)
		fg_mesh.size = Vector2(max(0.001, width * r), 0.2)
		fg_mesh.center_offset = Vector3(-width * 0.5 + width * r * 0.5, 0, 0)

	func set_color(c: Color) -> void:
		fg_mat.albedo_color = c
