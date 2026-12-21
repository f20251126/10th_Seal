// Cave rock: dark layered stone with lighter floor dust, warm red glow near lava (COLOR.r) and
// scattered mineral glints.
shader_type spatial;
render_mode diffuse_burley, cull_disabled;

uniform vec3 rock : source_color = vec3(0.24, 0.2, 0.17);
uniform vec3 rock_light : source_color = vec3(0.42, 0.36, 0.3);
uniform vec3 dust : source_color = vec3(0.45, 0.39, 0.31);

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vnoise(vec3 p) {
    vec3 i = floor(p), f = fract(p);
    vec3 u = f * f * (3.0 - 2.0 * f);
    float a = mix(mix(hash(i), hash(i + vec3(1, 0, 0)), u.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), u.x), u.y);
    float b = mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), u.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), u.x), u.y);
    return mix(a, b, u.z);
}

void vertex() {
    wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
    float n1 = vnoise(wpos * 0.35), n2 = vnoise(wpos * 1.7), n3 = vnoise(wpos * 6.0);
    float strata = 0.8 + 0.2 * sin(wpos.y * 2.2 + n1 * 5.0);
    vec3 col = mix(rock, rock_light, n1 * 0.7 + n2 * 0.3) * strata * (0.85 + 0.25 * n3);
    float floor_w = smoothstep(0.55, 0.85, wnrm.y);
    col = mix(col, dust * (0.85 + 0.3 * n2), floor_w);
    float glint = step(0.985, vnoise(wpos * 11.0)) * (1.0 - floor_w);
    float heat = COLOR.r;
    ALBEDO = col;
    EMISSION = vec3(1.0, 0.35, 0.08) * heat * (0.25 + 0.5 * n2) * (1.0 - floor_w * 0.5) + vec3(0.5, 0.8, 0.9) * glint * 0.6;
    ROUGHNESS = 0.92;
    NORMAL_MAP = normalize(vec3(n2 - 0.5, n3 - 0.5, 1.6)) * 0.5 + 0.5;
}
