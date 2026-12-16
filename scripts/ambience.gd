extends RefCounted
## Ambiente del mapa (pasos 5 a 8 del pipeline visual):
##   5. Luces: luna fría + faroles cálidos en las esquinas + luces de facción.
##   6. Niebla: volumétrica suave arriba y niebla densa en el vacío de abajo.
##   7. Partículas: en el espacio no llueve, así que va polvo estelar, chispas de forja
##      en la base roja, motas cuánticas en la base azul y un disco de acreción en el núcleo.
##   8. Post-proceso: glow, contraste, oclusión ambiental, reflejos, viñeta y grano.
## La legibilidad del combate manda: todo está calibrado para no tapar héroes ni habilidades.
## Con calidad baja (menú o --gfx=bajo) se apagan la niebla volumétrica, SSAO, SSR y
## se reducen las partículas.

const GD := preload("res://scripts/game_data.gd")

static var high_quality := true


static func build(parent: Node3D) -> void:
	_environment(parent)
	_sun(parent)
	_post(parent)
	_star_dust(parent)


static func _environment(parent: Node3D) -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()

	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/cielo.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.5, 0.55)
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.1
	env.tonemap_white = 6.0

	env.glow_enabled = true
	env.glow_intensity = 0.75
	env.glow_strength = 1.0
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	for i in 7:
		env.set_glow_level(i, i in [1, 2, 3, 4])

	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.08

	# Niebla de altura: el vacío bajo las plataformas se pierde en bruma violeta.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.12, 0.08, 0.2)
	env.fog_light_energy = 1.0
	env.fog_density = 0.0015
	env.fog_height = -3.0
	env.fog_height_density = 0.04
	env.fog_sky_affect = 0.0

	if high_quality:
		env.ssao_enabled = true
		env.ssao_radius = 1.5
		env.ssao_intensity = 1.6
		env.ssr_enabled = true
		env.ssr_max_steps = 48
		env.ssr_fade_in = 0.2
		env.ssr_fade_out = 2.0
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.012
		env.volumetric_fog_albedo = Color(0.75, 0.75, 0.85)
		env.volumetric_fog_anisotropy = 0.5
		env.volumetric_fog_length = 90.0
		env.volumetric_fog_ambient_inject = 0.15
		env.volumetric_fog_sky_affect = 0.0

	we.environment = env
	parent.add_child(we)


static func _sun(parent: Node3D) -> void:
	# Luz de "luna": fría y no muy fuerte, para que los faroles y las facciones resalten.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, 35, 0)
	sun.light_color = Color(0.86, 0.88, 1.0)
	sun.light_energy = 1.0
	sun.light_volumetric_fog_energy = 0.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	parent.add_child(sun)
	# Contraluz cálido muy débil desde el lado de la forja, espejado por uno frío.
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, -145, 0)
	rim.light_color = Color(0.55, 0.5, 0.8)
	rim.light_energy = 0.25
	rim.light_volumetric_fog_energy = 0.0
	parent.add_child(rim)


## Luz puntual sin sombras (barata). Las de los faroles calientan un poco más la niebla.
static func light(parent: Node3D, pos: Vector3, color: Color, light_range: float, energy: float, lamp := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.omni_range = light_range
	l.light_energy = energy
	l.omni_attenuation = 0.8 if lamp else 1.2
	l.light_volumetric_fog_energy = 2.5 if lamp else 1.0
	l.light_specular = 0.8
	parent.add_child(l)
	return l


static func _post(parent: Node3D) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 0 # por debajo del HUD (capa 1): el grano no ensucia los textos
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/post.gdshader")
	if not high_quality:
		m.set_shader_parameter("grain", 0.0)
	rect.material = m
	layer.add_child(rect)
	parent.add_child(layer)


# ---------------------------------------------------------------- partículas

static func _soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.25, Color(1, 1, 1, 0.6))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t


static func _particles(parent: Node3D, pos: Vector3, amount: int, lifetime: float, pm: ParticleProcessMaterial, size: float, energy: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.position = pos
	p.amount = maxi(8, amount if high_quality else amount / 3)
	p.lifetime = lifetime
	p.preprocess = lifetime
	p.process_material = pm
	p.visibility_aabb = AABB(Vector3(-100, -20, -100), Vector3(200, 40, 200))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_dot()
	m.albedo_color = Color(energy, energy, energy)
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	q.material = m
	p.draw_pass_1 = q
	parent.add_child(p)
	return p


static func _fade(c: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(c, 0.0))
	g.set_color(1, Color(c, 0.0))
	g.add_point(0.2, c)
	g.add_point(0.75, Color(c, c.a * 0.7))
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


## Polvo estelar que flota por todo el mapa (el reemplazo de la lluvia).
static func _star_dust(parent: Node3D) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(85, 6, 85)
	pm.direction = Vector3(1, 0.2, -1)
	pm.spread = 60.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.8
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 6.0
	pm.color_ramp = _fade(Color(0.75, 0.85, 1.0, 0.55))
	_particles(parent, Vector3(0, 3.5, 0), 700, 14.0, pm, 0.16, 1.2)


## Chispas de forja (rojo) o motas cuánticas (azul). Misma cantidad para los dos.
static func base_particles(parent: Node3D, center: Vector3, radius: float, team: int) -> void:
	var c: Color = GD.TEAM_COLORS[team]
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = radius + 1.5
	pm.emission_ring_inner_radius = radius - 3.0
	pm.emission_ring_height = 0.5
	pm.direction = Vector3.UP
	pm.spread = 20.0
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	if team == 1:
		pm.initial_velocity_min = 1.5
		pm.initial_velocity_max = 3.5
		pm.gravity = Vector3(0, 0.6, 0)
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 1.2
		pm.color_ramp = _fade(Color(1.0, 0.55, 0.18, 0.95))
	else:
		pm.initial_velocity_min = 0.6
		pm.initial_velocity_max = 1.6
		pm.gravity = Vector3(0, 0.3, 0)
		pm.tangential_accel_min = 0.8
		pm.tangential_accel_max = 1.6
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 0.8
		pm.color_ramp = _fade(Color(0.45, 0.85, 1.0, 0.95))
	_particles(parent, center + Vector3(0, 0.2, 0), 160, 4.5, pm, 0.22, 1.4)


## Disco de acreción del núcleo: partículas que giran y caen hacia el centro, y su luz.
static func core_effects(parent: Node3D, center: Vector3, color: Color) -> void:
	light(parent, center + Vector3(0, 3.5, 0), color, 24.0, 3.2)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 9.5
	pm.emission_ring_inner_radius = 6.5
	pm.emission_ring_height = 0.3
	pm.direction = Vector3.UP
	pm.spread = 10.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.4
	pm.gravity = Vector3.ZERO
	pm.radial_accel_min = -3.0
	pm.radial_accel_max = -1.5
	pm.tangential_accel_min = 3.0
	pm.tangential_accel_max = 5.0
	pm.damping_min = 0.5
	pm.damping_max = 1.0
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	pm.color_ramp = _fade(Color(color.lerp(Color.WHITE, 0.35), 0.9))
	_particles(parent, center + Vector3(0, 0.4, 0), 220, 3.0, pm, 0.25, 1.3)


## Fuego de brasero o de forja: llamas que suben y se apagan.
static func fire(parent: Node3D, pos: Vector3, size: float) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.3 * size
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = 1.2 * size
	pm.initial_velocity_max = 2.4 * size
	pm.gravity = Vector3(0, 1.5, 0)
	pm.damping_min = 1.0
	pm.damping_max = 2.0
	pm.scale_min = 0.7
	pm.scale_max = 1.3
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1.0))
	curve.add_point(Vector2(1, 0.2))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
	g.set_color(1, Color(0.8, 0.1, 0.0, 0.0))
	g.add_point(0.4, Color(1.0, 0.45, 0.1, 0.9))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	_particles(parent, pos, 40, 0.8, pm, 0.55 * size, 1.6)


## Cascada de energía que cae al vacío desde el borde de una plataforma.
static func cascade(parent: Node3D, pos: Vector3, outward: Vector3, color: Color) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.0, 0.05, 1.0)
	pm.direction = (outward * 0.4 + Vector3.DOWN).normalized()
	pm.spread = 6.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 2.0
	pm.gravity = Vector3(0, -7.0, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	pm.color_ramp = _fade(Color(color.lightened(0.3), 0.9))
	_particles(parent, pos, 90, 1.6, pm, 0.3, 1.6)
