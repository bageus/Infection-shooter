shader_type spatial;
// Costume cloth: the vertex colour gets wrinkles and soft tone variation from 3D noise in object space
// (no UVs needed, sticks to the skinned cloth), so a flat-coloured shell no longer reads as a painted sack.

uniform float wrinkle_scale = 7.0;
uniform float wrinkle_strength = 0.35;
uniform float tone_variation = 0.2;
uniform float roughness_value = 0.86;

varying vec3 obj;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float height(vec3 p) {
	// stretched along y so the wrinkles hang like folds
	vec3 q = p * wrinkle_scale * vec3(1.0, 0.45, 1.0);
	return vnoise(q) * 0.65 + vnoise(q * 2.3) * 0.35;
}

void vertex() {
	obj = VERTEX;
}

void fragment() {
	float h = height(obj);
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	NORMAL = normalize(abs(det) * NORMAL - wrinkle_strength * 0.02 * grad);
	float tone = 1.0 - tone_variation * 0.5 + tone_variation * h;
	ALBEDO = COLOR.rgb * tone;
	ROUGHNESS = roughness_value;
}
