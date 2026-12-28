//!HOOK MAIN
//!BIND HOOKED
//!DESC Luminance line sharpening

#define STRENGTH 0.65

float lum(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

vec4 hook() {
    vec4 c = HOOKED_tex(HOOKED_pos);
    vec2 p = HOOKED_pt;
    float n = lum(HOOKED_tex(HOOKED_pos + vec2(0.0, -p.y)).rgb);
    float s = lum(HOOKED_tex(HOOKED_pos + vec2(0.0, p.y)).rgb);
    float w = lum(HOOKED_tex(HOOKED_pos + vec2(-p.x, 0.0)).rgb);
    float e = lum(HOOKED_tex(HOOKED_pos + vec2(p.x, 0.0)).rgb);
    float y = lum(c.rgb);
    float low = min(y, min(min(n, s), min(w, e)));
    float high = max(y, max(max(n, s), max(w, e)));
    float detail = y - (n + s + w + e) * 0.25;
    // Suppress flat-region noise and limit overshoot around line art.
    float mask = smoothstep(0.012, 0.10, high - low);
    float delta = clamp(detail * STRENGTH * mask, -(y - low) * 0.45, (high - y) * 0.45);
    return vec4(clamp(c.rgb + vec3(delta), 0.0, 1.0), c.a);
}
