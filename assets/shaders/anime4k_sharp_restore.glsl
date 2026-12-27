// Anime4K Ultra-Sharp Detail Restore (Anti-Smear, Strong Edge Recovery) for libmpv
//!HOOK MAIN
//!BIND HOOKED
//!DESC Anime4K-Sharp-Restore (Ultra Crisp Line Recovery)

#define CAS_SHARPEN 1.75
#define LINE_THIN 0.46
#define LINE_DARKEN 0.36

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

    float lc = luma(c);
    float lN = luma(n), lS = luma(s), lW = luma(w), lE = luma(e);
    float lNW = luma(nw), lNE = luma(ne), lSW = luma(sw), lSE = luma(se);

    float gx = (lNE + 2.0 * lE + lSE) - (lNW + 2.0 * lW + lSW);
    float gy = (lSW + 2.0 * lS + lSE) - (lNW + 2.0 * lN + lNE);
    float grad = clamp(sqrt(gx * gx + gy * gy), 0.0, 1.0);

    // 1. AMD CAS-inspired Contrast Adaptive Sharpening (crisp without plastic smear)
    vec3 minCross = min(min(n, s), min(w, e));
    vec3 maxCross = max(max(n, s), max(w, e));
    vec3 minAll = min(minCross, min(min(nw, ne), min(sw, se)));
    vec3 maxAll = max(maxCross, max(max(nw, ne), max(sw, se)));

    vec3 avg8 = (n + s + w + e) * 0.16 + (nw + ne + sw + se) * 0.09;
    float edgeMask = smoothstep(0.05, 0.36, grad);

    // 2. Gentle directional line thinning toward darkest neighbor along edge
    vec3 thinned = mix(c, minAll, edgeMask * LINE_THIN * smoothstep(0.86, 0.15, lc));

    // 3. High-frequency detail boost
    vec3 sharp = thinned + (thinned - avg8) * (0.82 + edgeMask * 1.35) * CAS_SHARPEN;
    sharp = clamp(sharp, minAll * 0.93, maxAll * 1.02 + 0.008);

    // 4. Crisp ink line accent
    float inkMask = smoothstep(0.09, 0.42, grad) * smoothstep(0.76, 0.12, lc);
    sharp *= (1.0 - inkMask * LINE_DARKEN);

    // 5. Micro chroma pop for clean cel-shaded anime
    float lOut = luma(sharp);
    sharp = mix(vec3(lOut), sharp, 1.08);

    return vec4(clamp(sharp, 0.0, 1.0), center.a);
}
