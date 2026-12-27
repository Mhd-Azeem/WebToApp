import argparse,re,base64,json,html
from urllib.parse import urlsplit
from pathlib import Path
p=argparse.ArgumentParser()
p.add_argument('--url',required=True); p.add_argument('--name',required=True); p.add_argument('--package',required=True)
p.add_argument('--orientation',choices=['auto','portrait','landscape'],default='auto')
p.add_argument('--icon-base64',default='')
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
kotlin_url=json.dumps(url,ensure_ascii=False)[1:-1].replace('
orientation={'auto':'unspecified','portrait':'portrait','landscape':'landscape'}[a.orientation]
main.write_text((Path(__file__).with_name('generated_activity.kt')).read_text().replace('__WEB_URL__', kotlin_url))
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
manifest.write_text(s)
if a.icon_base64:
    try:
        icon_xml=src/'res/drawable/app_icon.xml'
        if icon_xml.exists(): icon_xml.unlink()
        (src/'res/drawable/app_icon.jpg').write_bytes(base64.b64decode(a.icon_base64))
    except Exception as e:
        print("Custom icon could not be decoded; using default icon:",e)
# The cropper is builder-only; the generated app no longer references it.
s=gradle.read_text()
s=re.sub(r'^.*android-image-cropper.*\n','',s,flags=re.M)
s=re.sub(r'applicationId = "[^"]*"',f'applicationId = "{pkg}"',s); gradle.write_text(s)
,r'\
orientation={'auto':'unspecified','portrait':'portrait','landscape':'landscape'}[a.orientation]
main.write_text((Path(__file__).with_name('generated_activity.kt')).read_text().replace('__WEB_URL__', kotlin_url))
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
s=re.sub(r'android:label="[^"]*"',f'android:label="{name}"',s); s=re.sub(r'android:screenOrientation="[^"]*"',f'android:screenOrientation="{orientation}"',s)
# Cropper is needed by the builder only, not by generated website apps.
s=re.sub(r'\s*<activity android:name="com\.canhub\.cropper\.CropImageActivity"[^>]*/>','',s)
manifest.write_text(s)
if a.icon_base64:
    try:
        icon_xml=src/'res/drawable/app_icon.xml'
        if icon_xml.exists(): icon_xml.unlink()
        (src/'res/drawable/app_icon.jpg').write_bytes(base64.b64decode(a.icon_base64))
    except Exception as e:
        print("Custom icon could not be decoded; using default icon:",e)
s=gradle.read_text(); s=re.sub(r'applicationId = "[^"]*"',f'applicationId = "{pkg}"',s); gradle.write_text(s)
)
name=html.escape(name,quote=True)
orientation={'auto':'unspecified','portrait':'portrait','landscape':'landscape'}[a.orientation]
main.write_text((Path(__file__).with_name('generated_activity.kt')).read_text().replace('__WEB_URL__', kotlin_url))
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
s=re.sub(r'android:label="[^"]*"',f'android:label="{name}"',s); s=re.sub(r'android:screenOrientation="[^"]*"',f'android:screenOrientation="{orientation}"',s)
# Cropper is needed by the builder only, not by generated website apps.
s=re.sub(r'\s*<activity android:name="com\.canhub\.cropper\.CropImageActivity"[^>]*/>','',s)
manifest.write_text(s)
if a.icon_base64:
    try:
        icon_xml=src/'res/drawable/app_icon.xml'
        if icon_xml.exists(): icon_xml.unlink()
        (src/'res/drawable/app_icon.jpg').write_bytes(base64.b64decode(a.icon_base64))
    except Exception as e:
        print("Custom icon could not be decoded; using default icon:",e)
s=gradle.read_text(); s=re.sub(r'applicationId = "[^"]*"',f'applicationId = "{pkg}"',s); gradle.write_text(s)
