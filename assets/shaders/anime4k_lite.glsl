// Anime4K Lite (Performance Tier) - Crisp Line Repair & Sharpen for libmpv
//!HOOK MAIN
//!BIND HOOKED
//!DESC Anime4K-Lite (Line Repair + Sharpen)

#define STRENGTH 1.10
#define CLAMP_STRENGTH 0.55
#define LINE_DARKEN 0.24

float luma(vec3 c) {
    return dot(c, vec3(0.299, 0.587, 0.114));
}

vec4 hook() {
    vec2 pt = HOOKED_pt;
    vec4 center = HOOKED_tex(HOOKED_pos);
    vec3 c  = center.rgb;

    vec3 n  = HOOKED_tex(HOOKED_pos + vec2( 0.0, -pt.y)).rgb;
    vec3 s  = HOOKED_tex(HOOKED_pos + vec2( 0.0,  pt.y)).rgb;
    vec3 w  = HOOKED_tex(HOOKED_pos + vec2(-pt.x,  0.0)).rgb;
    vec3 e  = HOOKED_tex(HOOKED_pos + vec2( pt.x,  0.0)).rgb;
    vec3 nw = HOOKED_tex(HOOKED_pos + vec2(-pt.x, -pt.y)).rgb;
    vec3 ne = HOOKED_tex(HOOKED_pos + vec2( pt.x, -pt.y)).rgb;
    vec3 sw = HOOKED_tex(HOOKED_pos + vec2(-pt.x,  pt.y)).rgb;
    vec3 se = HOOKED_tex(HOOKED_pos + vec2( pt.x,  pt.y)).rgb;

    float lN = luma(n), lS = luma(s), lW = luma(w), lE = luma(e);
    float lNW = luma(nw), lNE = luma(ne), lSW = luma(sw), lSE = luma(se);
    float gx = (lNE + 2.0 * lE + lSE) - (lNW + 2.0 * lW + lSW);
    float gy = (lSW + 2.0 * lS + lSE) - (lNW + 2.0 * lN + lNE);
    float grad = clamp(sqrt(gx * gx + gy * gy), 0.0, 1.0);

    vec3 minRGB = min(min(min(n, s), min(w, e)), c);
    vec3 maxRGB = max(max(max(n, s), max(w, e)), c);
    vec3 avgCross = (n + s + w + e) * 0.25;

    // 偏锐化的边缘增强（线条更实、更利落）
    vec3 detail = (c - avgCross) * (0.60 + grad * 1.45) * STRENGTH;
    vec3 enhanced = c + detail;

    enhanced = clamp(enhanced, minRGB - 0.015 * (1.0 - CLAMP_STRENGTH), maxRGB + 0.015 * (1.0 - CLAMP_STRENGTH));

    float lc = luma(c);
    float edgeDark = smoothstep(0.09, 0.45, grad) * smoothstep(0.80, 0.14, lc);
    enhanced *= (1.0 - edgeDark * LINE_DARKEN);

    return vec4(clamp(enhanced, 0.0, 1.0), center.a);
}
