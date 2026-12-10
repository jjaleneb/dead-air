shader_type canvas_item;
// Screen-wide look drawn over the 3D view (but under the HUD):
// a worn 1980s VHS tape on top of the film grade (fringing, split toning,
// grain, vignette). vhs_amount = 0 turns the tape effects off entirely;
// the booth raises it as the Static value climbs.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float grain_amount : hint_range(0.0, 0.2) = 0.045;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.5;
uniform float aberration : hint_range(0.0, 0.01) = 0.0018;
// Warm the mids and cool the shadows a touch, like the moodboards.
uniform vec3 shadow_tint = vec3(0.92, 0.97, 1.08);
uniform vec3 highlight_tint = vec3(1.06, 1.0, 0.9);
// ---- VHS ----
uniform float vhs_amount : hint_range(0.0, 1.0) = 0.6;
// Tape resolution is low: colour smears sideways much more than brightness does.
uniform float chroma_bleed : hint_range(0.0, 0.02) = 0.006;
uniform float scanline_strength : hint_range(0.0, 0.5) = 0.12;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise1(float x) {
	float i = floor(x);
	return mix(hash(vec2(i, 0.0)), hash(vec2(i + 1.0, 0.0)), smoothstep(0.0, 1.0, fract(x)));
}

vec3 rgb2yiq(vec3 c) {
	return vec3(dot(c, vec3(0.299, 0.587, 0.114)),
				dot(c, vec3(0.596, -0.274, -0.322)),
				dot(c, vec3(0.211, -0.523, 0.312)));
}

vec3 yiq2rgb(vec3 y) {
	return vec3(y.x + 0.956 * y.y + 0.621 * y.z,
				y.x - 0.272 * y.y - 0.647 * y.z,
				y.x - 1.106 * y.y + 1.703 * y.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	float v = vhs_amount;

	// Tape wobble: each line is nudged sideways a little, and a slow tracking
	// band rolls up the screen pushing its lines further out.
	float line_jitter = (noise1(uv.y * 240.0 + TIME * 30.0) - 0.5) * 0.0012 * v;
	float band_y = fract(TIME * 0.035);
	float band = smoothstep(0.035, 0.0, abs(uv.y - band_y)) * v;
	float band_shift = band * (noise1(uv.y * 900.0 + TIME * 80.0) - 0.3) * 0.012;
	// Head-switching noise: the bottom few lines of a VHS frame are torn.
	float head = smoothstep(0.025, 0.0, 1.0 - uv.y) * v;
	float head_shift = head * (hash(vec2(floor(uv.y / px.y), floor(TIME * 24.0))) - 0.5) * 0.04;
	uv.x += line_jitter + band_shift + head_shift;

	// Chromatic aberration (lens) + chroma bleed (tape): sample luma sharp,
	// colour from a smeared horizontal average shifted to the right.
	vec2 from_center = uv - 0.5;
	vec2 shift = from_center * aberration * 2.0;
	vec3 base = vec3(
		texture(screen_tex, uv + shift).r,
		texture(screen_tex, uv).g,
		texture(screen_tex, uv - shift).b);
	vec3 yiq = rgb2yiq(base);
	if (v > 0.0) {
		vec3 smear = vec3(0.0);
		for (int i = 0; i < 6; i++) {
			float o = (float(i) - 1.0) * chroma_bleed * v / 3.0;
			smear += rgb2yiq(texture(screen_tex, uv + vec2(o, 0.0)).rgb);
		}
		smear /= 6.0;
		yiq.yz = mix(yiq.yz, smear.yz, 0.85 * v) * (1.0 - 0.18 * v);   // a little washed out
	}
	vec3 color = yiq2rgb(yiq);

	// Split toning: tint dark areas cool and bright areas warm.
	float luma = dot(color, vec3(0.299, 0.587, 0.114));
	color *= mix(shadow_tint, highlight_tint, smoothstep(0.05, 0.6, luma));

	// Scanlines and the bright snow inside the tracking band.
	float scan = 0.5 + 0.5 * sin(uv.y / px.y * 3.14159);
	color *= 1.0 - scanline_strength * v * scan;
	float snow = hash(vec2(floor(uv.x / px.x / 2.0), floor(uv.y / px.y)) + fract(TIME * 7.0));
	color += (snow - 0.5) * 0.25 * (band + head);

	// Grain: new random noise every frame, strongest in the mid-tones.
	float noise = hash(uv / px + fract(TIME * 13.0) * 100.0) - 0.5;
	color += noise * (grain_amount + 0.03 * v) * (1.0 - abs(luma - 0.5));

	// Vignette: darken toward the corners.
	float vig = smoothstep(0.85, 0.3, length(from_center * vec2(1.25, 1.0)));
	color *= mix(1.0 - vignette_strength, 1.0, vig);

	COLOR = vec4(color, 1.0);
}
