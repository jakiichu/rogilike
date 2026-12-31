shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float progress : hint_range(0.0, 1.0);
uniform bool spin = false;
varying vec2 plane;

void vertex() {
    plane = VERTEX.xz;
}

void fragment() {
    float t = progress;
    float turn = spin ? mix(-2.2, 2.2, t) : mix(-0.65, 0.95, t);
    vec2 axis = vec2(sin(turn), -cos(turn));
    float angle = acos(clamp(dot(normalize(plane), axis), -1.0, 1.0));
    float span = (spin ? 2.8 : 1.85) * (1.0 - 0.45 * smoothstep(0.35, 1.0, t));
    float taper = max(0.0, 1.0 - pow(angle / span, 2.0));
    float radius = 0.83 + 0.17 * smoothstep(0.0, 0.48, t);
    float width = taper * mix(0.27, 0.035, smoothstep(0.22, 1.0, t));
    float depth = radius - length(plane);
    float aa = max(fwidth(depth), 0.002);
    float blade = smoothstep(-aa, aa, depth) * (1.0 - smoothstep(width-aa, width+aa, depth));
    float glow = 0.38 * exp(-abs(depth) * 17.0);
    float light = 1.0 - smoothstep(0.12, 0.93, depth / max(width, 0.001));
    vec3 ember = vec3(1.0, 0.045, 0.012);
    vec3 edge = mix(vec3(1.0, 0.42, 0.09), vec3(1.0, 0.95, 0.72), light);
    ALBEDO = mix(ember, edge, blade * light);
    ALPHA = max(blade, glow) * smoothstep(0.0, 0.1, taper) * (1.0 - smoothstep(0.52, 1.0, t));
}
