class_name UiSkin
extends RefCounted
## Storybook look shared by the HUD, menu and overlays: Fredoka (project default font), wood-framed panels
## (9-slice, pre-scaled art so corners are drawn 1:1) and warm colours. Falls back to flat boxes when art is missing.

const INK: Color = Color(0.33, 0.19, 0.08)
const ORANGE: Color = Color(0.93, 0.49, 0.1)
const GOLD: Color = Color(1.0, 0.78, 0.2)
const CREAM: Color = Color(1.0, 0.96, 0.84)
const OUTLINE_LIGHT: Color = Color(1.0, 0.97, 0.88)


static func box(id: String, margin_x: int, margin_y: int, tint: Color = Color.WHITE) -> StyleBox:
	var texture: Texture2D = ArtLoader.tex(id)
	if texture == null:
		var flat := StyleBoxFlat.new()
		flat.bg_color = CREAM.darkened(0.1) * tint
		flat.border_color = Color(0.7, 0.45, 0.15)
		flat.set_border_width_all(4)
		flat.set_corner_radius_all(10)
		return flat
	var style := StyleBoxTexture.new()
	style.texture = texture
	style.texture_margin_left = margin_x
	style.texture_margin_right = margin_x
	style.texture_margin_top = margin_y
	style.texture_margin_bottom = margin_y
	style.modulate_color = tint
	return style


## A framed panel; `rect` is in the 640-wide layout space of its parent.
static func panel(rect: Rect2, id: String = "ui_panel", margin_x: int = 50, margin_y: int = 50) -> Panel:
	var node := Panel.new()
	node.position = rect.position
	node.size = rect.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_stylebox_override("panel", box(id, margin_x, margin_y))
	return node


## A panel with the cat peeking over its top edge. Returns the panel; the cat is its sibling added after it.
static func dialog(parent: Node, rect: Rect2) -> void:
	var frame: Panel = panel(rect)
	parent.add_child(frame)
	var cat_tex: Texture2D = CatRoster.peek()
	if cat_tex != null:
		var cat := TextureRect.new()
		cat.add_to_group("cat_peek")
		cat.texture = cat_tex
		cat.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cat.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cat.stretch_mode = TextureRect.STRETCH_SCALE
		cat.size = cat_tex.get_size() * 0.7
		cat.position = Vector2(rect.position.x + (rect.size.x - cat.size.x) * 0.5, rect.position.y - cat.size.y + 22.0)
		parent.add_child(cat)


static func label(node: Label, font_size: int, color: Color = INK, outline: Color = Color(0, 0, 0, 0), outline_size: int = 0) -> void:
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", color)
	node.add_theme_color_override("font_outline_color", outline)
	node.add_theme_constant_override("outline_size", outline_size)


static func button(text: String, rect: Rect2) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.position = rect.position
	btn.size = rect.size
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", box("ui_button", 40, 26))
	btn.add_theme_stylebox_override("hover", box("ui_button", 40, 26, Color(1.1, 1.1, 1.1)))
	btn.add_theme_stylebox_override("pressed", box("ui_button", 40, 26, Color(0.85, 0.85, 0.85)))
	btn.add_theme_font_size_override("font_size", 28)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		btn.add_theme_color_override(color_name, Color.WHITE)
	btn.add_theme_color_override("font_outline_color", INK)
	btn.add_theme_constant_override("outline_size", 7)
	return btn


## The peeking cat of every dialog follows the selected cat.
static func refresh_peeks(tree: SceneTree) -> void:
	tree.call_group("cat_peek", "set_texture", CatRoster.peek())


const _CIRCLE_SHADER: String = """shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	c.a *= smoothstep(0.5, 0.46, distance(UV, vec2(0.5)));
	COLOR = c;
}"""


## Round portrait of a cat on a cream plate with an orange rim.
static func avatar(index: int, diameter: float) -> Control:
	var root := Control.new()
	root.custom_minimum_size = Vector2(diameter, diameter)
	root.size = Vector2(diameter, diameter)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var plate := Panel.new()
	plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rim := StyleBoxFlat.new()
	rim.bg_color = CREAM
	rim.border_color = Color(0.85, 0.55, 0.15)
	rim.set_border_width_all(maxi(2, roundi(diameter * 0.05)))
	rim.set_corner_radius_all(int(diameter))
	plate.add_theme_stylebox_override("panel", rim)
	root.add_child(plate)
	var face_tex: Texture2D = ArtLoader.tex("cat_face_" + CatRoster.id_of(index))
	if face_tex != null:
		var face := TextureRect.new()
		face.texture = face_tex
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_SCALE
		face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var shader := Shader.new()
		shader.code = _CIRCLE_SHADER
		var material := ShaderMaterial.new()
		material.shader = shader
		face.material = material
		root.add_child(face)
	return root
