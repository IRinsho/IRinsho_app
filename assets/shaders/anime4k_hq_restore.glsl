// Anime4K HQ Pass 2: Line Reconstruction, Thinning & Adaptive Sharpening
//!HOOK MAIN
//!BIND HOOKED
//!DESC Anime4K-HQ Pass 2 (Restore + Line Thin + Crisp Sharpen)

#define SHARPEN_STRENGTH 1.15
#define LINE_PUSH_STRENGTH 0.42
#define LINE_DARKEN 0.22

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

    // Compute gradient magnitude & direction
    float gx = (lNE + 2.0 * lE + lSE) - (lNW + 2.0 * lW + lSW);
    float gy = (lSW + 2.0 * lS + lSE) - (lNW + 2.0 * lN + lNE);
    float grad = clamp(sqrt(gx * gx + gy * gy), 0.0, 1.0);

    // Push-grad line thinning toward darkest neighbor along the strongest edge
    vec3 minNeighbor = min(min(min(n, s), min(w, e)), min(min(nw, ne), min(sw, se)));
    vec3 maxNeighbor = max(max(max(n, s), max(w, e)), max(max(nw, ne), max(sw, se)));
    vec3 avg8 = (n + s + w + e) * 0.15 + (nw + ne + sw + se) * 0.10;

    // Anime4K-style gradient push: pull blurry edge pixels slightly toward darker contour
    float isLine = smoothstep(0.08, 0.45, grad);
    vec3 pushed = mix(c, minNeighbor, isLine * LINE_PUSH_STRENGTH * smoothstep(0.85, 0.18, lc));

    // Contrast-adaptive unsharp mask on reconstructed edges
    vec3 detail = (pushed - avg8) * (0.55 + isLine * 1.35) * SHARPEN_STRENGTH;
    vec3 enhanced = pushed + detail;

    // Anti-ringing clamp
    enhanced = clamp(enhanced, minNeighbor * 0.96, maxNeighbor * 1.02 + 0.01);

    // Darken crisp ink lines without crushing shadow detail
    float inkMask = smoothstep(0.14, 0.52, grad) * smoothstep(0.72, 0.12, lc);
    enhanced *= (1.0 - inkMask * LINE_DARKEN);

    // Subtle saturation boost for vivid anime colors
    float lOut = luma(enhanced);
    enhanced = mix(vec3(lOut), enhanced, 1.06);

    return vec4(clamp(enhanced, 0.0, 1.0), center.a);
}
