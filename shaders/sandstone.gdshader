// Dressed sandstone blocks for the stepwell and shrines: world-space, so the blocks keep the
// same size on every wall and step, with mortar lines, weathering and slight colour per block.
shader_type spatial;
render_mode diffuse_burley, cull_disabled;

uniform vec3 stone : source_color = vec3(0.80, 0.63, 0.44);
uniform vec3 stone_dark : source_color = vec3(0.62, 0.46, 0.31);
uniform float block_h = 0.42;
uniform float block_w = 0.95;

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

// Returns (mortar amount, block id) for a 2D face where y runs up the courses.
vec2 blocks(vec2 p) {
    float row = floor(p.y / block_h);
    float x = p.x / block_w + mod(row, 2.0) * 0.5;
    vec2 f = vec2(fract(x), fract(p.y / block_h));
    float edge = min(min(f.x, 1.0 - f.x) * block_w, min(f.y, 1.0 - f.y) * block_h);
    return vec2(1.0 - smoothstep(0.012, 0.03, edge), hash(vec2(floor(x), row)));
}

void vertex() {
    wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
    vec3 an = abs(wnrm);
    vec2 bx = blocks(vec2(wpos.z, wpos.y));
    vec2 bz = blocks(vec2(wpos.x, wpos.y));
    vec2 by = blocks(vec2(wpos.x, wpos.z * 0.45 / block_h));   // floor slabs
    vec3 w = pow(an, vec3(6.0)); w /= (w.x + w.y + w.z);
    vec2 b = bx * w.x + by * w.y + bz * w.z;
    float grain = vnoise(wpos.xz * 3.0 + wpos.y * 2.0) * 0.5 + vnoise((wpos.xy + wpos.zy) * 9.0) * 0.5;
    float weather = smoothstep(0.35, 0.9, vnoise(wpos.xz * 0.15 + wpos.y * 0.3));
    vec3 col = mix(stone, stone_dark, b.y * 0.45 + weather * 0.35);
    col *= 0.88 + 0.2 * grain;
    col = mix(col, stone_dark * 0.55, b.x * 0.85);
    // darker toward the water, like damp stone
    col *= mix(0.72, 1.0, smoothstep(-8.0, -2.0, wpos.y));
    ALBEDO = col;
    ROUGHNESS = mix(0.88, 1.0, b.x);
    AO = 1.0 - b.x * 0.6;
}
