// Day and night sky: colours set from world.gd as time passes, a sun (or moon) disc with a soft
// glow from the directional light, and stars that come out after dusk.
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.25, 0.5, 0.69);
uniform vec3 horizon_color : source_color = vec3(0.95, 0.86, 0.71);
uniform vec3 ground_color : source_color = vec3(0.29, 0.42, 0.35);
uniform float night = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void sky() {
    float y = EYEDIR.y;
    vec3 col = mix(horizon_color, top_color, smoothstep(0.0, 0.55, y));
    if (y < 0.0) {
        col = mix(horizon_color, ground_color, smoothstep(0.0, -0.25, y));
    }
    if (LIGHT0_ENABLED) {
        float d = dot(EYEDIR, LIGHT0_DIRECTION);
        float disc = smoothstep(0.9993, 0.9997, d);
        float glow = pow(max(d, 0.0), 48.0) * 0.35 + pow(max(d, 0.0), 6.0) * 0.08 * (1.0 - night);
        col += LIGHT0_COLOR * (disc * (night > 0.5 ? 2.5 : 10.0) + glow) * min(LIGHT0_ENERGY, 1.5);
    }
    if (!AT_CUBEMAP_PASS && night > 0.01 && y > 0.0) {
        vec2 uv = vec2(atan(EYEDIR.x, EYEDIR.z) * 160.0, asin(clamp(y, -1.0, 1.0)) * 160.0);
        vec2 cell = floor(uv);
        float h = hash(cell);
        vec2 f = fract(uv) - 0.5;
        float star = step(0.992, h) * smoothstep(0.35, 0.0, length(f)) * (0.6 + 0.4 * sin(TIME * (1.0 + h * 3.0) + h * 50.0));
        col += vec3(0.9, 0.93, 1.0) * star * night * smoothstep(0.0, 0.25, y);
    }
    COLOR = col;
}
