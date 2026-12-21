// Molten rock: slow-moving glowing cracks between dark cooling crust.
shader_type spatial;
render_mode unshaded;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 45758.5453); }
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
    vec2 p = wpos.xz * 0.35;
    float t = TIME * 0.15;
    float n = vnoise(p + vec2(t, -t * 0.7)) * 0.6 + vnoise(p * 2.3 - vec2(t * 1.3, t)) * 0.4;
    float crack = smoothstep(0.42, 0.5, n) * (1.0 - smoothstep(0.5, 0.62, n));
    float hot = smoothstep(0.35, 0.75, vnoise(p * 0.7 + t * 0.5));
    vec3 crust = vec3(0.12, 0.04, 0.02);
    vec3 glow = mix(vec3(1.0, 0.25, 0.02), vec3(1.0, 0.75, 0.2), hot);
    ALBEDO = mix(crust + glow * 0.45 * hot, glow * 1.6, crack + hot * 0.35);
}
