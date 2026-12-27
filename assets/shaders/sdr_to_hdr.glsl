// SDR to HDR Inverse Tone-Mapping (Crisp Highlight Expansion) for libmpv
//!HOOK MAIN
//!BIND HOOKED
//!DESC SDR-to-HDR (Highlight Expand + Micro Contrast)

// Peak ratio controlled gently via libmpv target-peak / eq properties.
#define HIGHLIGHT_START 0.56
#define HIGHLIGHT_BOOST 0.28
#define SHADOW_DEPTH 0.06
#define GAMUT_SAT 1.12

float luma(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

vec4 hook() {
    vec4 center = HOOKED_tex(HOOKED_pos);
    vec3 c = clamp(center.rgb, 0.0, 1.0);

    // Subtle S-curve micro-contrast so dark scenes stay deep and crisp
    float y = luma(c);
    float shadowMask = 1.0 - smoothstep(0.0, 0.35, y);
    vec3 lin = max(c - vec3(shadowMask * SHADOW_DEPTH * y), 0.0);

    // Inverse tone-mapping curve on upper midtones / highlights for HDR punch
    float hiMask = smoothstep(HIGHLIGHT_START, 1.0, y);
    float gain = 1.0 + hiMask * hiMask * HIGHLIGHT_BOOST;
    vec3 hdr = lin * gain;

    // Gentle soft shoulder to avoid harsh clipping while keeping specular sparkle
    hdr = hdr / (vec3(1.0) + max(hdr - vec3(0.92), 0.0) * 0.45);

    // Mild gamut / saturation expansion mimicking BT.2020 HDR vibrancy
    float yOut = luma(hdr);
    hdr = mix(vec3(yOut), hdr, GAMUT_SAT);

    return vec4(clamp(hdr, 0.0, 1.0), center.a);
}
