// Falling water: a sheet that bows out over the lip, streaks of foam racing downward,
// clearer blue-green water between them, ragged edges and churning white where it lands.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform vec3 deep : source_color = vec3(0.28, 0.58, 0.64);
uniform vec3 foam : source_color = vec3(0.93, 0.97, 0.97);
uniform float speed = 1.6;
uniform float seed = 0.0;
uniform float bulge = 0.7;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
    // UV.y: 0 at the top lip, 1 where it lands. The sheet bows forward near the top, then falls.
    float fall = UV.y;
    VERTEX.z += bulge * sin(fall * 3.14159) * (1.0 - fall * 0.4) + sin(TIME * 2.0 + UV.x * 9.0 + seed) * 0.05;
}

void fragment() {
    vec2 uv = UV;
    float t = TIME * speed;
    float accel = uv.y * uv.y;                      // water speeds up as it falls
    float streak = vnoise(vec2(uv.x * 24.0 + seed, accel * 6.0 - t * 4.0)) * 0.6 + vnoise(vec2(uv.x * 58.0 + seed, accel * 14.0 - t * 7.5)) * 0.4;
    float white = smoothstep(0.5, 0.82, streak);
    float ragged = vnoise(vec2(uv.y * 8.0 - t * 2.0, seed)) * 0.1;
    float edge = smoothstep(0.0, 0.14 + ragged, uv.x) * smoothstep(1.0, 0.86 - ragged, uv.x);
    float bottom = smoothstep(0.85, 1.0, uv.y);
    float lip = smoothstep(0.06, 0.0, uv.y);
    vec3 col = mix(deep, foam, clamp(white + bottom * 0.85 + lip * 0.5, 0.0, 1.0));
    ALBEDO = col;
    EMISSION = col * 0.12;
    ROUGHNESS = 0.15;
    SPECULAR = 0.7;
    ALPHA = clamp((0.45 + white * 0.45 + bottom * 0.35) * edge, 0.0, 0.92);
}
