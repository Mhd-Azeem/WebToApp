import argparse,re,base64,json,html
from urllib.parse import urlsplit
from pathlib import Path
p=argparse.ArgumentParser()
p.add_argument('--url',required=True); p.add_argument('--name',required=True); p.add_argument('--package',required=True)
p.add_argument('--orientation',choices=['auto','portrait','landscape'],default='auto')
p.add_argument('--icon-base64',default='')
p.add_argument('--splash-color',default='#000000')
p.add_argument('--icon-background',default='#000000')
p.add_argument('--lite-mode',action='store_true')
# The generated Android UI is authored in the Kotlin template below, not the builder XML.
# Dock expand/collapse state is persisted per installed app.
a=p.parse_args()
root=Path(__file__).resolve().parents[1]/'android-template'; src=root/'app/src/main'
main=src/'java/com/webtoapp/template/MainActivity.kt'; layout=src/'res/layout/activity_main.xml'; manifest=src/'AndroidManifest.xml'; gradle=root/'app/build.gradle.kts'
url=a.url.strip(); name=a.name.strip(); pkg=a.package
parsed=urlsplit(url)
if parsed.scheme not in ('http','https') or not parsed.hostname or parsed.username or parsed.password or any(ord(c)<32 for c in url):
    p.error('A valid HTTP(S) URL without credentials is required')
if not re.fullmatch(r'[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+',pkg):
    p.error('Invalid package name')
if not name or len(name)>80 or any(ord(c)<32 for c in name):
    p.error('Invalid app name')
kotlin_url=json.dumps(url,ensure_ascii=False)[1:-1].replace('$',r'\$')
name=html.escape(name,quote=True)
for color in (a.splash_color,a.icon_background):
    if not re.fullmatch(r'#[0-9A-Fa-f]{6}',color):
        p.error('Brand colors must use #RRGGBB')
orientation={'auto':'unspecified','portrait':'portrait','landscape':'landscape'}[a.orientation]
main.write_text((Path(__file__).with_name('generated_activity.kt')).read_text().replace('__WEB_URL__', kotlin_url).replace('__LITE_DEFAULT__',str(a.lite_mode).lower()))
# A true foreground service handles downloads after the activity is left or replaced.
service=src/'java/com/webtoapp/template/DownloadService.kt'
service.write_text((Path(__file__).with_name('download_service.kt')).read_text())
player=src/'java/com/webtoapp/template/VideoPlayerActivity.kt'
player.write_text((Path(__file__).with_name('video_player.kt')).read_text())
layout.write_text('''<?xml version="1.0" encoding="utf-8"?><androidx.swiperefreshlayout.widget.SwipeRefreshLayout xmlns:android="http://schemas.android.com/apk/res/android" android:id="@+id/swipeRefresh" android:layout_width="match_parent" android:layout_height="match_parent"><WebView android:id="@+id/webView" android:layout_width="match_parent" android:layout_height="match_parent" /></androidx.swiperefreshlayout.widget.SwipeRefreshLayout>''')
s=manifest.read_text()
if 'android.permission.FOREGROUND_SERVICE_DATA_SYNC' not in s:
    s=s.replace('<uses-permission android:name="android.permission.INTERNET" />',
     '<uses-permission android:name="android.permission.INTERNET" />\n'
     '    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />\n'
     '    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_DATA_SYNC" />\n'
     '    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />')
if 'android:name=".VideoPlayerActivity"' not in s:
    s=s.replace('</application>','<activity android:name=".VideoPlayerActivity" '
     'android:exported="false" android:supportsPictureInPicture="true" '
     'android:configChanges="screenSize|smallestScreenSize|screenLayout|orientation|uiMode" />\n    </application>')
if 'android:name=".DownloadService"' not in s:
    s=s.replace('</application>','<service android:name=".DownloadService" android:exported="false" '
     'android:foregroundServiceType="dataSync" />\n    </application>')
s=re.sub(r'android:label="[^"]*"',lambda _:f'android:label="{name}"',s); s=re.sub(r'android:screenOrientation="[^"]*"',f'android:screenOrientation="{orientation}"',s)
# Cropper is needed by the builder only, not by generated website apps.
s=re.sub(r'\s*<activity android:name="com\.canhub\.cropper\.CropImageActivity"[^>]*/>','',s)
s=s.replace('</application>','<activity android:name=".OfflineActivity" android:exported="false" />\n<activity android:name=".PrivateActivity" android:exported="false" />\n</application>')
s=s.replace('<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />','<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />')
manifest.write_text(s)
for module, target in [('offline_activity.kt','OfflineActivity.kt'),('private_activity.kt','PrivateActivity.kt')]:
    (main.parent/target).write_text(Path(__file__).with_name(module).read_text())
if a.icon_base64:
    try:
        icon_xml=src/'res/drawable/app_icon.xml'
        if icon_xml.exists(): icon_xml.unlink()
        (src/'res/drawable/app_icon.jpg').write_bytes(base64.b64decode(a.icon_base64))
    except Exception as e:
        print("Custom icon could not be decoded; using default icon:",e)
s=gradle.read_text()
s=re.sub(r'^.*android-image-cropper.*\n','',s,flags=re.M)
s=s.replace('dependencies {','dependencies {\n    implementation("androidx.webkit:webkit:1.12.1")')
s=re.sub(r'applicationId = "[^"]*"',f'applicationId = "{pkg}"',s); gradle.write_text(s)

# Native system splash and adaptive launcher branding.
res=src/'res'
values31=res/'values-v31'; values31.mkdir(exist_ok=True)
(values31/'generated_splash.xml').write_text(f'''<resources>
<style name="Theme.WebToApp.GeneratedSplash" parent="Theme.WebToApp">
<item name="android:windowSplashScreenBackground">{a.splash_color}</item>
<item name="android:windowSplashScreenAnimatedIcon">@drawable/app_icon</item>
<item name="android:windowBackground">{a.splash_color}</item>
</style></resources>''')
(res/'values'/'generated_splash.xml').write_text(f'''<resources>
<style name="Theme.WebToApp.GeneratedSplash" parent="Theme.WebToApp">
<item name="android:windowBackground">{a.splash_color}</item>
</style></resources>''')
(res/'values'/'generated_launcher_colors.xml').write_text(f'<resources><color name="generated_launcher_background">{a.icon_background}</color></resources>')
adaptive=res/'mipmap-anydpi-v26'; adaptive.mkdir(exist_ok=True)
(adaptive/'app_launcher.xml').write_text(f'''<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
<background android:drawable="@color/generated_launcher_background"/>
<foreground android:drawable="@drawable/app_icon"/>
</adaptive-icon>''')
(res/'values'/'generated_icon.xml').write_text('<resources><item type="mipmap" name="app_launcher">@drawable/app_icon</item></resources>')
s=manifest.read_text().replace('android:icon="@drawable/app_icon"','android:icon="@mipmap/app_launcher"')
s=s.replace('android:allowBackup="true"','android:allowBackup="false"')
s=s.replace('android:name=".MainActivity"','android:name=".MainActivity" android:theme="@style/Theme.WebToApp.GeneratedSplash"')
manifest.write_text(s)
