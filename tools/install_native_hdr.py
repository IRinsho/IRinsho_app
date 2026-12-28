"""Install Android HDR playback into the Flutter-generated Android project."""
from pathlib import Path

root = Path("android")
activity = root / "app/src/main/kotlin/xyz/irinsho/irinsho_app"
activity.mkdir(parents=True, exist_ok=True)
for name in ("MainActivity.kt", "NativeHdrActivity.kt", "ReminderReceiver.kt", "PlaybackService.kt"):
    (activity / name).write_text((Path("native/android") / name).read_text(encoding="utf-8"), encoding="utf-8")

manifest = root / "app/src/main/AndroidManifest.xml"
text = manifest.read_text(encoding="utf-8")
# Emby servers can use a user-configured local HTTP address.
if "android:usesCleartextTraffic" not in text:
    text = text.replace("<application", '<application android:usesCleartextTraffic="true"', 1)
for permission in ("android.permission.POST_NOTIFICATIONS", "android.permission.RECEIVE_BOOT_COMPLETED",
                   "android.permission.FOREGROUND_SERVICE", "android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"):
    if permission not in text:
        text = text.replace("<application", f'<uses-permission android:name="{permission}" />\n    <application', 1)
if "xyz.irinsho.irinsho_app.ReminderReceiver" not in text:
    text = text.replace("</application>", """
        <receiver android:name="xyz.irinsho.irinsho_app.ReminderReceiver" android:exported="false">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED" />
                <action android:name="android.intent.action.TIMEZONE_CHANGED" />
            </intent-filter>
        </receiver>
    </application>""")
if "xyz.irinsho.irinsho_app.PlaybackService" not in text:
    text = text.replace("</application>", """
        <service android:name="xyz.irinsho.irinsho_app.PlaybackService"
            android:exported="false" android:foregroundServiceType="mediaPlayback" />
    </application>""")
if "xyz.irinsho.irinsho_app.NativeHdrActivity" not in text:
    text = text.replace("</application>", """
        <activity
            android:name="xyz.irinsho.irinsho_app.NativeHdrActivity"
            android:exported="false"
            android:screenOrientation="landscape"
            android:theme="@android:style/Theme.Material.NoActionBar" />
    </application>""")
manifest.write_text(text, encoding="utf-8")

# Android Keystore keys cannot be restored on a different device. Exclude
# encrypted preferences from cloud backup and device transfers.
xml_dir = root / "app/src/main/res/xml"
xml_dir.mkdir(parents=True, exist_ok=True)
exclusions = '<exclude domain="sharedpref" path="FlutterSecureStorage.xml" />'
(xml_dir / "lumiark_backup.xml").write_text(
    f'<?xml version="1.0" encoding="utf-8"?>\n<full-backup-content>{exclusions}</full-backup-content>\n',
    encoding="utf-8")
(xml_dir / "lumiark_data_extraction.xml").write_text(
    f'<?xml version="1.0" encoding="utf-8"?>\n<data-extraction-rules><cloud-backup>{exclusions}</cloud-backup>'
    f'<device-transfer>{exclusions}</device-transfer></data-extraction-rules>\n', encoding="utf-8")
text = manifest.read_text(encoding="utf-8")
if "android:fullBackupContent" not in text:
    text = text.replace("<application", '<application android:fullBackupContent="@xml/lumiark_backup"', 1)
if "android:dataExtractionRules" not in text:
    text = text.replace("<application", '<application android:dataExtractionRules="@xml/lumiark_data_extraction"', 1)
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
