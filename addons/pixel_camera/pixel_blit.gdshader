// PixelCamera's upscale: every screen pixel takes the one texel it lies in, so each art pixel is exactly
// `factor` x `factor` screen pixels and nothing is averaged. `origin_px` is where the texture's top-left corner
// lies on screen (the snap's leftover moves it smoothly).
//
// With `ss` above 1 the texture holds ss x ss samples per texel and the texel is ONE of them, never a blend:
// the middle sample, unless another is much brighter (a neon strip, a tracer, a ring thinner than a texel),
// which then wins, so thin bright lines stay whole. A dark (ink) texel is never brightened.
//
// Then, optionally: an ordered Bayer 4x4 dither on lightness, anchored to the world through `cell`, and an
// OKLab posterize that limits lightness levels, chroma and hues while keeping each colour's own hue.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D low_tex : filter_nearest, repeat_disable;
uniform vec2 origin_px = vec2(0.0);
uniform float factor = 3.0;
uniform int ss = 1;
uniform float bright_min = 0.55;   // a rescued sample is at least this bright (luma)
uniform float bright_gap = 0.22;   // and this much brighter than the texel's own sample
uniform float ink_max = 0.05;      // a texel this dark is ink and stays ink
uniform vec2 cell = vec2(0.0);     // the camera's whole-texel position mod 4 (world-anchored dither)
uniform float dither = 0.0;
uniform bool dither_gradients_only = true;
uniform vec3 posterize = vec3(0.0); // x lightness levels, y chroma step, z hue steps (0 = off)

const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

vec3 linear_to_srgb(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

vec3 to_oklab(vec3 srgb) {
	vec3 c = srgb_to_linear(srgb);
	float l = 0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b;
	float m = 0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b;
	float s = 0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b;
	l = pow(max(l, 0.0), 1.0 / 3.0); m = pow(max(m, 0.0), 1.0 / 3.0); s = pow(max(s, 0.0), 1.0 / 3.0);
	return vec3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s);
}

vec3 from_oklab(vec3 lab) {
	float l = lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z;
	float m = lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z;
	float s = lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z;
	l = l * l * l; m = m * m * m; s = s * s * s;
	return linear_to_srgb(vec3(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
		-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
		-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s));
}

vec3 pick_texel(ivec2 ti) {
	int n = max(ss, 1);
	if (n == 1) {
		return texelFetch(low_tex, ti, 0).rgb;
	}
	ivec2 base = ti * n;
	vec3 pick = texelFetch(low_tex, base + ivec2(n / 2), 0).rgb;
	float lp = luma(pick);
	if (lp > ink_max) {
		vec3 brightest = pick;
		for (int y = 0; y < 4; y++) {
			if (y >= n) break;
			for (int x = 0; x < 4; x++) {
				if (x >= n) break;
				vec3 c = texelFetch(low_tex, base + ivec2(x, y), 0).rgb;
				if (luma(c) > luma(brightest)) brightest = c;
			}
		}
		float lb = luma(brightest);
		if (lb > bright_min && lb - lp > bright_gap) {
			pick = brightest;
		}
	}
	return pick;
}

void fragment() {
	int n = max(ss, 1);
	ivec2 size = textureSize(low_tex, 0) / n;
	vec2 t = (FRAGCOORD.xy - origin_px) / factor;
	ivec2 ti = clamp(ivec2(floor(t)), ivec2(0), size - ivec2(1));
	vec3 col = pick_texel(ti);
	if (dither > 0.0 || posterize.x > 0.0 || posterize.y > 0.0 || posterize.z > 0.0) {
		vec3 lab = to_oklab(col);
		if (dither > 0.0) {
			float amount = dither;
			if (dither_gradients_only) {
				// dither only where the picture is a gentle slope (light falloff), never on flats or hard edges
				float a = luma(pick_texel(clamp(ti + ivec2(1, 0), ivec2(0), size - 1)));
				float b = luma(pick_texel(clamp(ti - ivec2(1, 0), ivec2(0), size - 1)));
				float c = luma(pick_texel(clamp(ti + ivec2(0, 1), ivec2(0), size - 1)));
				float d = luma(pick_texel(clamp(ti - ivec2(0, 1), ivec2(0), size - 1)));
				float g = max(abs(a - b), abs(c - d));
				amount *= smoothstep(0.004, 0.02, g) * (1.0 - smoothstep(0.08, 0.16, g));
			}
			ivec2 bi = ivec2(mod(vec2(ti) + cell, 4.0));
			float bv = BAYER[bi.y * 4 + bi.x] / 16.0 - 0.5;
			float step_l = posterize.x > 0.0 ? 1.0 / posterize.x : 1.0 / 12.0;
			lab.x += bv * step_l * amount;
		}
		if (posterize.x > 0.0) {
			lab.x = floor(lab.x * posterize.x + 0.5) / posterize.x;
		}
		float ch = length(lab.yz);
		if (ch > 0.0001 && (posterize.y > 0.0 || posterize.z > 0.0)) {
			float h = atan(lab.z, lab.y);
			if (posterize.y > 0.0) {
				ch = floor(ch / posterize.y + 0.5) * posterize.y;
			}
			if (posterize.z > 0.0) {
				float st = 6.2831853 / posterize.z;
				h = floor(h / st + 0.5) * st;
			}
			lab.yz = vec2(cos(h), sin(h)) * ch;
		}
		col = from_oklab(lab);
	}
	COLOR = vec4(col, 1.0);
}
