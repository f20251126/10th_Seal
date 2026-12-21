// Island ground: grass with soft colour variation, Ground023 forest floor on trails and camp,
// sand (darker where wet) on the beach, and rock on steep slopes. Paint weights come in COLOR.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D floor_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_rough : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D floor_ao : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 grass_dark : source_color = vec3(0.24, 0.36, 0.13);
uniform vec3 grass_light : source_color = vec3(0.45, 0.56, 0.22);
uniform vec3 sand_dry : source_color = vec3(0.88, 0.79, 0.6);
uniform vec3 sand_wet : source_color = vec3(0.62, 0.54, 0.4);
uniform vec3 rock : source_color = vec3(0.4, 0.37, 0.32);
uniform float tile = 2.6;
uniform float snow = 0.0;          // snowy mountains: flat ground turns white, steep rock stays dark

varying vec3 wpos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
    wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    vec2 uv = wpos.xz / tile;
    vec3 fa = texture(floor_albedo, uv).rgb;
    vec3 fn = texture(floor_normal, uv).rgb;
    float fr = texture(floor_rough, uv).r;
    float fao = texture(floor_ao, uv).r;
    float big = vnoise(wpos.xz * 0.06), mid = vnoise(wpos.xz * 0.35), fine = vnoise(wpos.xz * 3.1);
    vec3 grass = mix(grass_dark, grass_light, big * 0.7 + mid * 0.3);
    grass *= 0.82 + 0.3 * fine;
    grass = mix(grass, fa * vec3(0.75, 0.95, 0.55), 0.18);
    float grain = vnoise(wpos.xz * 9.0);
    vec3 sand = mix(sand_dry, sand_wet, COLOR.a) * (0.93 + 0.12 * grain);
    float ripple = sin(wpos.x * 2.3 + vnoise(wpos.xz * 0.5) * 6.0) * 0.5 + 0.5;
    sand *= 0.97 + 0.05 * ripple;
    float strata = 0.85 + 0.15 * sin(wpos.y * 1.7 + vnoise(wpos.xz * 0.2) * 4.0);   // layered cliff bands
    vec3 stone = rock * (0.78 + 0.35 * mid) * (0.9 + 0.2 * fine) * strata;
    stone = mix(stone, stone * vec3(1.08, 0.97, 0.86), big);                       // warmer patches
    float w_floor = clamp(COLOR.g + (mid - 0.5) * 0.35 * COLOR.g, 0.0, 1.0);
    vec3 col = grass;
    col = mix(col, fa * 1.08, w_floor);
    col = mix(col, stone, COLOR.b);
    col = mix(col, sand, COLOR.r);
    if (snow > 0.0) {
        vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
        float flat_ground = smoothstep(0.55, 0.85, wn.y);
        vec3 snowcol = vec3(0.9, 0.93, 0.98) * (0.94 + 0.08 * mid) * (0.97 + 0.04 * fine);
        vec3 ice = vec3(0.62, 0.8, 0.9) * (0.9 + 0.15 * big);
        vec3 track = mix(snowcol, fa * 0.75 + vec3(0.25), 0.35);
        vec3 s = mix(snowcol, track, COLOR.g);
        s = mix(s, ice, COLOR.a);
        col = mix(stone * 0.85, s, flat_ground * (1.0 - COLOR.b * 0.6));
    }
    ALBEDO = col;
    NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), fn, 0.35 + 0.65 * w_floor * (1.0 - COLOR.r));
    ROUGHNESS = mix(mix(0.92, fr, w_floor), 0.55, COLOR.r * COLOR.a);
    SPECULAR = 0.35;
    AO = mix(1.0, fao, w_floor);
    AO_LIGHT_AFFECT = 0.4;
}
