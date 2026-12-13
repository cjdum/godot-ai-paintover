// A painted place's surface. The painting (made from a capture of the blockout, from a fixed view) is projected back onto the
// geometry along that view's right and up axes, so every face shows the part of the painting that was painted over it.
//
// Light is live: the painting is the surface colour, your lamps light it, and parts that were painted bright and saturated
// (neon, screens, lit windows) give off their own light. Floors can be wet: a planar mirror camera (planar_mirror.gd) draws the
// scene upside down, and the floor shows it in standing water and a thin film.
shader_type spatial;
render_mode cull_back;

uniform vec3 base : source_color = vec3(0.5);   // the label colour (blockout view, and what unpainted faces show)
uniform bool label_view = false;                // draw the flat label colour only (for capture and for building the blockout)
uniform sampler2D paint_tex : source_color, filter_linear_mipmap;
uniform bool paint_on = false;
uniform vec3 paint_x = vec3(1.0, 0.0, 0.0);     // the capture view's right axis
uniform vec3 paint_y = vec3(0.0, 1.0, 0.0);     // the capture view's up axis
uniform vec2 paint_min = vec2(0.0);             // the painting's lower-left corner along those axes, in metres
uniform vec2 paint_size = vec2(1.0);            // the painting's size along those axes, in metres
uniform vec3 shift = vec3(0.0);                 // how far this surface was slid from where it was painted (parallax layers)
uniform float lit_k = 1.0;                      // how much live light the painting takes
uniform float own_k = 0.16;                     // how much of the painting shows with no light on it (no black holes)
uniform float glow_k = 0.7;                     // emission of parts painted as light sources
uniform float glow_min = 0.6;                   // how bright a painted pixel must be to count as a light source...
uniform float glow_sat = 0.12;                  // ...and how saturated
uniform bool is_floor = false;                  // a floor: no painted glow; wet if a mirror is given
uniform sampler2D mirror_tex : source_color, filter_nearest, repeat_disable;
uniform vec2 mirror_texel = vec2(0.002, 0.004);
uniform float mirror_k = 0.0;                   // 0: dry. 1: wet, with reflections
uniform float puddles = 1.0;                    // 0: an even polished floor (indoors). 1: standing water in low places
uniform float wet_film = 0.14;                  // reflection everywhere outside the puddles

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	if (label_view) {
		ALBEDO = base;
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	} else {
		vec3 c = base;
		if (paint_on) {
			vec3 pp = wpos - shift;
			vec2 uv = vec2((dot(pp, paint_x) - paint_min.x) / paint_size.x, 1.0 - (dot(pp, paint_y) - paint_min.y) / paint_size.y);
			vec2 e = min(uv, 1.0 - uv);
			c = mix(vec3(0.02, 0.024, 0.04), texture(paint_tex, uv).rgb, smoothstep(0.0, 0.02, min(e.x, e.y)));
		}
		float hi = max(c.r, max(c.g, c.b));
		float sat = hi - min(c.r, min(c.g, c.b));
		float own = paint_on && !is_floor ? smoothstep(glow_min, glow_min + 0.32, hi) * smoothstep(glow_sat, glow_sat + 0.28, sat) : 0.0;
		ALBEDO = c * lit_k;
		EMISSION = c * (own_k + own * glow_k);
		if (is_floor && mirror_k > 0.0) {
			vec2 q = wpos.xz;
			float pool = smoothstep(0.52, 0.66, noise(q * 0.34) * 0.7 + noise(q * 1.3) * 0.3) * puddles;
			float wet = max(pool, wet_film * (1.0 + noise(q * 2.7)));
			float w = sin(q.x * 3.1 + q.y * 5.7 - TIME * 0.6) + sin(-q.x * 4.3 + q.y * 3.9 + TIME * 0.5);
			vec2 muv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + vec2(0.0, round(w * 0.6 * pool)) * mirror_texel;
			vec3 acc = vec3(0.0);
			for (int k = -2; k <= 2; k++) {
				acc += texture(mirror_tex, muv + vec2(0.0, float(k) * (2.0 - pool)) * mirror_texel).rgb;
			}
			acc /= 5.0;
			// bright lights run toward the viewer down the wet floor
			vec3 run = vec3(0.0);
			for (int k = 1; k <= 12; k++) {
				vec3 a2 = texture(mirror_tex, muv + vec2(0.0, float(k)) * mirror_texel).rgb;
				run = max(run, a2 * (1.0 - float(k) / 13.0) * step(0.55, max(a2.r, max(a2.g, a2.b))));
			}
			ALBEDO = c * lit_k * mix(1.0, 0.55, pool);
			EMISSION = c * own_k * mix(1.0, 0.5, pool) + (acc * acc * 0.88 * wet + run * 0.2 * wet) * mirror_k;
		}
		ROUGHNESS = 0.9;
		SPECULAR = 0.1;
	}
}
