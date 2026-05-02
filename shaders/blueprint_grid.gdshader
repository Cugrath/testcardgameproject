shader_type canvas_item;

// Subtle white grid over a deep blueprint blue, drawn directly from screen
// pixels so the cell size stays visually constant regardless of the host
// ColorRect's dimensions. Two scales — fine cell pattern + thicker major
// gridline every N cells — to evoke an engineering drawing.

uniform vec4 bg_color : source_color = vec4(0.05, 0.20, 0.42, 1.0);
uniform vec4 line_color : source_color = vec4(1.0, 1.0, 1.0, 0.06);
uniform vec4 major_line_color : source_color = vec4(1.0, 1.0, 1.0, 0.12);
uniform float cell_size = 28.0;
uniform float major_every = 5.0;
uniform float line_width = 1.0;
uniform float major_width = 1.2;

void fragment() {
	vec2 p = FRAGCOORD.xy;
	vec2 cell_pos = mod(p, vec2(cell_size));
	float minor_h = step(cell_pos.x, line_width);
	float minor_v = step(cell_pos.y, line_width);
	float minor = max(minor_h, minor_v);

	vec2 major_period = vec2(cell_size * major_every);
	vec2 major_pos = mod(p, major_period);
	float major_h = step(major_pos.x, major_width);
	float major_v = step(major_pos.y, major_width);
	float major = max(major_h, major_v);

	vec4 col = bg_color;
	col = mix(col, line_color, minor * line_color.a);
	col = mix(col, major_line_color, major * major_line_color.a);
	COLOR = col;
}
