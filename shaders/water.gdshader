// Sea: rolling waves, turquoise shallows over sand, deep blue offshore, foam where it meets the beach.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 deep : source_color = vec3(0.03, 0.22, 0.33);
uniform vec3 shallow : source_color = vec3(0.2, 0.66, 0.63);
uniform vec3 foam_color : source_color = vec3(0.96, 0.98, 0.95);
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

varying vec3 wpos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 45758.5453); }
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float waves(vec2 p, float t) {
    return sin(p.x * 0.21 + t * 1.1) * 0.5 + sin(p.y * 0.17 - t * 0.9 + p.x * 0.05) * 0.5
         + sin((p.x + p.y) * 0.53 + t * 1.7) * 0.22 + (vnoise(p * 0.8 + t * 0.3) - 0.5) * 0.35;
}

void vertex() {
    wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    VERTEX.y += waves(wpos.xz, TIME) * 0.07;
}

void fragment() {
    float t = TIME;
    vec2 p = wpos.xz;
    float e = 0.35;
    float h = waves(p, t);
    float hx = waves(p + vec2(e, 0.0), t) - h;
    float hz = waves(p + vec2(0.0, e), t) - h;
    float ripple = vnoise(p * 2.4 + vec2(t * 0.6, t * 0.4)) - vnoise(p * 2.1 - vec2(t * 0.5, t * 0.3));
    vec3 n_world = normalize(vec3(-hx * 0.9 - ripple * 0.12, 1.0, -hz * 0.9 + ripple * 0.12));
    NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

    float depth = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
    vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
    vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
    vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
    view.xyz /= view.w;
    float water_depth = max(0.0, VERTEX.z - view.z);
    float shallowness = exp(-water_depth * 0.55);
    float foam_line = smoothstep(0.45, 0.0, water_depth) * (0.6 + 0.4 * sin(t * 1.4 + p.x * 0.7));
    float foam_noise = smoothstep(0.55, 0.85, vnoise(p * 1.7 + t * 0.4)) * smoothstep(1.4, 0.2, water_depth);
    float foam = clamp(foam_line + foam_noise * 0.6, 0.0, 1.0);
    float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
    vec3 col = mix(deep, shallow, shallowness);
    col = mix(col, vec3(0.62, 0.8, 0.88), fres * 0.45);
    ALBEDO = mix(col, foam_color, foam);
    ALPHA = clamp(mix(0.97, 0.45, shallowness) + foam * 0.5, 0.0, 1.0);
    ROUGHNESS = mix(0.04, 0.6, foam);
    METALLIC = 0.0;
    SPECULAR = 0.7;
}
