// Anime4K Fast Detail Restore (Sharp, Zero-Smear) for libmpv
//!HOOK MAIN
//!BIND HOOKED
//!DESC Anime4K-Detail-Fast (Sharp Line Repair)

#define STRENGTH 1.32
#define LINE_DARKEN 0.28
#define ANTI_RING 0.012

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

    // 偏锐利、零涂抹的高频细节增强
    vec3 detail = (c - avgCross) * (0.72 + grad * 1.55) * STRENGTH;
    vec3 enhanced = c + detail;
    enhanced = clamp(enhanced, minRGB - ANTI_RING, maxRGB + ANTI_RING);

    // 精细线条压暗加深，提升动漫线稿利落度
    float lc = luma(c);
    float edgeDark = smoothstep(0.08, 0.42, grad) * smoothstep(0.82, 0.14, lc);
    enhanced *= (1.0 - edgeDark * LINE_DARKEN);

    return vec4(clamp(enhanced, 0.0, 1.0), center.a);
}
