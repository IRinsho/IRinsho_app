"""Install Android HDR playback into the Flutter-generated Android project."""
from pathlib import Path

root = Path("android")
activity = root / "app/src/main/kotlin/xyz/irinsho/irinsho_app"
activity.mkdir(parents=True, exist_ok=True)
for name in ("MainActivity.kt", "NativeHdrActivity.kt"):
    (activity / name).write_text((Path("native/android") / name).read_text(encoding="utf-8"), encoding="utf-8")

manifest = root / "app/src/main/AndroidManifest.xml"
text = manifest.read_text(encoding="utf-8")
# Emby servers can use a user-configured local HTTP address.
if "android:usesCleartextTraffic" not in text:
    text = text.replace("<application", '<application android:usesCleartextTraffic="true"', 1)
if "xyz.irinsho.irinsho_app.NativeHdrActivity" not in text:
    text = text.replace("</application>", """
        <activity
            android:name="xyz.irinsho.irinsho_app.NativeHdrActivity"
            android:exported="false"
            android:screenOrientation="landscape"
            android:theme="@android:style/Theme.Material.NoActionBar" />
    </application>""")
manifest.write_text(text, encoding="utf-8")

gradle = root / "app/build.gradle.kts"
if not gradle.exists():
    raise RuntimeError("Expected Kotlin Gradle build file")
text = gradle.read_text(encoding="utf-8")
if "androidx.media3:media3-exoplayer" not in text:
    text += """
dependencies {
    implementation("androidx.media3:media3-exoplayer:1.9.2")
    implementation("androidx.media3:media3-ui:1.9.2")
}
"""
    gradle.write_text(text, encoding="utf-8")

properties = root / "gradle.properties"
text = properties.read_text(encoding="utf-8")
for key in ("org.gradle.caching=true", "org.gradle.parallel=true"):
    if key not in text:
        text += "\n" + key + "\n"
properties.write_text(text, encoding="utf-8")
