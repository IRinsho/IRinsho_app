// Anime4K HQ Pass 1: Highlight Clamp & Deblocking Pre-filter
//!HOOK MAIN
//!BIND HOOKED
//!DESC Anime4K-HQ Pass 1 (Clamp Highlights + Soft Denoise)

float luma(vec3 c) {
    return dot(c, vec3(0.299, 0.587, 0.114));
}

vec4 hook() {
    vec2 pt = HOOKED_pt;
    vec4 center = HOOKED_tex(HOOKED_pos);
    vec3 c = center.rgb;
    float lc = luma(c);

    vec3 n = HOOKED_tex(HOOKED_pos + vec2( 0.0, -pt.y)).rgb;
    vec3 s = HOOKED_tex(HOOKED_pos + vec2( 0.0,  pt.y)).rgb;
    vec3 w = HOOKED_tex(HOOKED_pos + vec2(-pt.x,  0.0)).rgb;
    vec3 e = HOOKED_tex(HOOKED_pos + vec2( pt.x,  0.0)).rgb;

    // Bilateral-like gentle denoise on flat anime regions (preserves sharp lines)
    float wn = exp(-pow((luma(n) - lc) * 14.0, 2.0));
    float ws = exp(-pow((luma(s) - lc) * 14.0, 2.0));
    float ww = exp(-pow((luma(w) - lc) * 14.0, 2.0));
    float we = exp(-pow((luma(e) - lc) * 14.0, 2.0));
    float wSum = 1.0 + wn + ws + ww + we;
    vec3 smoothCol = (c + n * wn + s * ws + w * ww + e * we) / wSum;

    // Clamp extreme highlight ringing before line reconstruction
    vec3 localMax = max(max(n, s), max(w, e));
    vec3 clamped = min(smoothCol, localMax + 0.03);
    vec3 outCol = mix(smoothCol, clamped, smoothstep(0.65, 0.95, lc) * 0.55);

    return vec4(clamp(outCol, 0.0, 1.0), center.a);
}
