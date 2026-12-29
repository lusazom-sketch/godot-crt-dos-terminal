shader_type canvas_item;

uniform float time : hint_range(0.0, 10000.0) = 0.0;

// ==== Phosphor Tint (for subtle center glow & bloom coloration) ====
uniform vec3 phosphor_tint : source_color = vec3(0.0, 1.0, 0.25);

// ==== Scanlines (thickened square-wave dark bands) ====
uniform float scanline_count : hint_range(50.0, 1200.0) = 340.0;
uniform float scanline_intensity : hint_range(0.0, 1.0) = 0.52;

// ==== Chromatic Aberration (optional; subtle edge R/B split) ====
uniform float chromatic_strength : hint_range(0.0, 0.01) = 0.0;
uniform float chromatic_radius : hint_range(0.0, 1.0) = 0.6;

// ==== Jitter (slow drift + per-frame micro jitter) ====
uniform float sway_amount : hint_range(0.0, 0.005) = 0.0012;
uniform float bob_amount : hint_range(0.0, 0.003) = 0.0006;
uniform float micro_amount : hint_range(0.0, 0.001) = 0.00025;

// ==== Barrel Curvature ====
uniform float barrel_strength : hint_range(-0.5, 0.5) = 0.05;

// ==== Optional Static Noise (default 0.0 for crisp image) ====
uniform float noise_strength : hint_range(0.0, 0.25) = 0.0;

// ==== Optional Glitch Tear (transient bursts driven from GDScript) ====
uniform float glitch_strength : hint_range(0.0, 1.0) = 0.0;

// ==== Phosphor Trail / Smear ====
uniform float phosphor_ghost : hint_range(0.0, 1.0) = 0.35;
uniform float phosphor_length : hint_range(0.0, 0.02) = 0.0032;
uniform float phosphor_decay : hint_range(0.0, 1.0) = 0.6;
uniform vec2 phosphor_dir = vec2(0.0, 1.0);
uniform bool phosphor_enabled = true;

// ==== Vignette / Flicker / Breathing ====
uniform float vignette_intensity : hint_range(0.0, 1.0) = 0.5;
uniform float center_brightness : hint_range(0.0, 0.2) = 0.025;
uniform float flicker_intensity : hint_range(0.0, 0.1) = 0.012;
uniform float breathing : hint_range(0.0, 0.05) = 0.012;

// ==== Bloom / Phosphor Glow (12-tap star blur) ====
uniform bool glow_enabled = true;
uniform float glow_intensity : hint_range(0.0, 0.3) = 0.08;
uniform float glow_strength : hint_range(0.0, 2.0) = 1.0;
uniform float glow_radius : hint_range(0.0, 0.02) = 0.005;
uniform float glow_threshold : hint_range(0.0, 0.5) = 0.05;

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;

float hash(float n) {
	return fract(sin(n) * 43758.5453123);
}

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

vec3 sample_screen(vec2 uv) {
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		return vec3(0.0);
	}
	return texture(SCREEN_TEXTURE, uv).rgb;
}

vec2 barrel_curve(vec2 uv, float strength) {
	vec2 diff = uv - vec2(0.5);
	float r2 = dot(diff, diff);
	return uv + diff * (strength * r2);
}

void fragment() {
	vec2 uv = SCREEN_UV;

	// ---- Subtle drift + micro jitter ----
	float frame = floor(time * 60.0);
	float micro_x = (hash(frame * 12.9898) - 0.5) * 2.0 * micro_amount;
	float micro_y = (hash(frame * 78.233) - 0.5) * 2.0 * micro_amount;
	float sway = sin(time * 0.8) * sway_amount + sin(time * 0.53 + 1.7) * sway_amount * 0.5;
	float bob = sin(time * 0.6 + 2.1) * bob_amount + sin(time * 0.41) * bob_amount * 0.4;
	vec2 jitter_uv = uv + vec2(sway + micro_x, bob + micro_y);

	// ---- Transient horizontal glitch tear ----
	if (glitch_strength > 0.001) {
		float slice = floor(uv.y * 28.0);
		float slice_rand = hash(slice * 37.1 + frame * 0.91);
		if (slice_rand > 0.72) {
			jitter_uv.x += (slice_rand - 0.86) * 0.14 * glitch_strength;
		}
	}

	// ---- Barrel curvature ----
	vec2 curve_uv = barrel_curve(jitter_uv, barrel_strength);

	// Mask out pixels outside curved CRT screen bezel
	if (curve_uv.x < 0.0 || curve_uv.x > 1.0 || curve_uv.y < 0.0 || curve_uv.y > 1.0) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		// ---- Phosphor persistence smear ----
		vec3 sharp = sample_screen(curve_uv);
		vec3 col = sharp;
		if (phosphor_enabled) {
			vec3 smear = sharp;
			float w = 1.0;
			float weight_sum = 1.0;
			for (int i = 1; i <= 4; i++) {
				w *= phosphor_decay;
				vec2 tap_uv = curve_uv - phosphor_dir * (phosphor_length * float(i));
				smear += sample_screen(tap_uv) * w;
				weight_sum += w;
			}
			smear /= weight_sum;
			col = mix(sharp, smear, phosphor_ghost);
		}

		// ---- Chromatic aberration (auto-boosted during glitch bursts) ----
		float ca_base = chromatic_strength + glitch_strength * 0.006;
		if (ca_base > 0.0001) {
			vec2 dir = uv - vec2(0.5);
			float dist = length(dir);
			float ca = smoothstep(0.0, chromatic_radius, dist);
			ca = ca * ca * ca_base;
			vec2 ca_off = dir / max(dist, 0.0001) * ca;
			col.r = sample_screen(curve_uv + ca_off).r;
			col.b = sample_screen(curve_uv - ca_off).b;
		}

		// ---- Scanlines ----
		float band = fract(uv.y * scanline_count);
		float dark = smoothstep(0.17, 0.5, abs(band - 0.5));
		col *= 1.0 - dark * scanline_intensity;

		// ---- Vignette + tinted center warmth ----
		float vdist = length(uv - vec2(0.5));
		float vignette = smoothstep(0.0, 1.0, 1.0 - vdist * 1.4);
		col *= mix(vignette, 1.0, 1.0 - vignette_intensity);
		col += phosphor_tint * center_brightness * (1.0 - smoothstep(0.0, 1.0, vdist * 1.4));

		// ---- Optional static noise ----
		if (noise_strength > 0.001) {
			float n = hash2(uv * vec2(420.0, 260.0) + vec2(frame * 1.7, frame * 3.1));
			col += phosphor_tint * (n - 0.5) * noise_strength;
		}

		// ---- Flicker + breathing ----
		float flicker = sin(time * 97.0 + uv.y * 13.0) * flicker_intensity;
		col += flicker * 0.4;
		float breath = 1.0 + sin(time * 1.7) * breathing + sin(time * 0.83 + 1.3) * breathing * 0.5;
		col *= breath;
		col = clamp(col, vec3(0.0), vec3(1.0));

		// ---- Phosphor bloom (12-tap star blur) ----
		if (glow_enabled) {
			col += phosphor_tint * glow_intensity * 0.05;
			vec3 blur = vec3(0.0);
			float R = glow_radius;
			blur += sample_screen(curve_uv + vec2(R, 0.0));
			blur += sample_screen(curve_uv + vec2(-R, 0.0));
			blur += sample_screen(curve_uv + vec2(0.0, R));
			blur += sample_screen(curve_uv + vec2(0.0, -R));
			blur += sample_screen(curve_uv + vec2(R * 0.71, R * 0.71));
			blur += sample_screen(curve_uv + vec2(-R * 0.71, R * 0.71));
			blur += sample_screen(curve_uv + vec2(R * 0.71, -R * 0.71));
			blur += sample_screen(curve_uv + vec2(-R * 0.71, -R * 0.71));
			blur += sample_screen(curve_uv + vec2(R * 2.2, 0.0));
			blur += sample_screen(curve_uv + vec2(-R * 2.2, 0.0));
			blur += sample_screen(curve_uv + vec2(0.0, R * 2.2));
			blur += sample_screen(curve_uv + vec2(0.0, -R * 2.2));
			blur /= 12.0;
			float glow_lum = max(blur.r, max(blur.g, blur.b));
			float bright = max(glow_lum - glow_threshold, 0.0);
			col += blur * bright * glow_strength;
			col = clamp(col, vec3(0.0), vec3(1.0));
		}

		COLOR = vec4(col, 1.0);
	}
}
