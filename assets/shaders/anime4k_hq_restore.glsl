// Anime4K HQ Pass 2: Aggressive Line Repair, Thinning & Crisp Sharpening
//!HOOK MAIN
//!BIND HOOKED
//!DESC Anime4K-HQ Pass 2 (Line Repair + Thin + High Sharpen)

#define SHARPEN_STRENGTH 1.55
#define LINE_PUSH_STRENGTH 0.58
#define LINE_DARKEN 0.34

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

    vec3 minNeighbor = min(min(min(n, s), min(w, e)), min(min(nw, ne), min(sw, se)));
    vec3 maxNeighbor = max(max(max(n, s), max(w, e)), max(max(nw, ne), max(sw, se)));
    vec3 avg8 = (n + s + w + e) * 0.15 + (nw + ne + sw + se) * 0.10;

    // 强力线条重建与收窄，修复模糊发虚的动漫黑线
    float isLine = smoothstep(0.06, 0.38, grad);
    vec3 pushed = mix(c, minNeighbor, isLine * LINE_PUSH_STRENGTH * smoothstep(0.88, 0.16, lc));

    // 高对比自适应锐化
    vec3 detail = (pushed - avg8) * (0.72 + isLine * 1.65) * SHARPEN_STRENGTH;
    vec3 enhanced = pushed + detail;

    // 防过冲白边
    enhanced = clamp(enhanced, minNeighbor * 0.94, maxNeighbor * 1.02 + 0.008);

    // 墨线加深修复
    float inkMask = smoothstep(0.10, 0.44, grad) * smoothstep(0.76, 0.10, lc);
    enhanced *= (1.0 - inkMask * LINE_DARKEN);

    // 轻度提升色度保持画面通透
    float lOut = luma(enhanced);
    enhanced = mix(vec3(lOut), enhanced, 1.07);

    return vec4(clamp(enhanced, 0.0, 1.0), center.a);
}
