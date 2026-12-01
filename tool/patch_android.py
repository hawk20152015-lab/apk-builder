# Patches the generated Android project: permanent signing key, desugaring,
# minSdk, notification permissions/receivers. Safe to run more than once.
import os, re, sys

app = 'android/app'
kts = os.path.join(app, 'build.gradle.kts')
groovy = os.path.join(app, 'build.gradle')
path = kts if os.path.exists(kts) else groovy
s = open(path).read()
is_kts = path.endswith('.kts')
key = os.path.abspath('keys/ikhtabirni.jks')
store_pass = os.environ.get('KEYSTORE_PASS', '')
has_key = os.path.exists(key) and store_pass
if not has_key:
    print('!! No permanent signing key (secrets KEYSTORE_B64 / KEYSTORE_PASS) - using the temporary debug key')

if has_key and 'ikhtabirni.jks' not in s:
    if is_kts:
        block = f'''
    signingConfigs {{
        create("perm") {{
            storeFile = file("{key}")
            storePassword = System.getenv("KEYSTORE_PASS")
            keyAlias = "ikhtabirni"
            keyPassword = System.getenv("KEYSTORE_PASS")
        }}
    }}
'''
    else:
        block = f'''
    signingConfigs {{
        perm {{
            storeFile file("{key}")
            storePassword System.getenv("KEYSTORE_PASS")
            keyAlias "ikhtabirni"
            keyPassword System.getenv("KEYSTORE_PASS")
        }}
    }}
'''
    s = re.sub(r'(android\s*\{)', lambda m: m.group(1) + block, s, count=1)
    if is_kts:
        s = s.replace('signingConfig = signingConfigs.getByName("debug")', 'signingConfig = signingConfigs.getByName("perm")')
    else:
        s = s.replace('signingConfig signingConfigs.debug', 'signingConfig signingConfigs.perm')

if 'CoreLibraryDesugaringEnabled' not in s:
    if is_kts:
        s = re.sub(r'(compileOptions\s*\{)', r'\1\n        isCoreLibraryDesugaringEnabled = true', s, count=1)
        s += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
    else:
        s = re.sub(r'(compileOptions\s*\{)', r'\1\n        coreLibraryDesugaringEnabled true', s, count=1)
        s += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n"

s = re.sub(r'minSdk\s*=\s*flutter\.minSdkVersion', 'minSdk = 24', s)
s = re.sub(r'minSdkVersion\s+flutter\.minSdkVersion', 'minSdkVersion 24', s)
open(path, 'w').write(s)
print(s)

m = 'android/app/src/main/AndroidManifest.xml'
x = open(m).read()
perms = ['android.permission.INTERNET', 'android.permission.POST_NOTIFICATIONS',
         'android.permission.RECEIVE_BOOT_COMPLETED', 'android.permission.VIBRATE']
for p in perms:
    if p not in x:
        x = x.replace('<application', f'<uses-permission android:name="{p}"/>\n    <application', 1)
if 'ScheduledNotificationReceiver' not in x:
    rec = '''
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON"/>
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
    </application>'''
    x = x.replace('</application>', rec, 1)
x = re.sub(r'android:label="[^"]*"', 'android:label="اختبرني"', x)
open(m, 'w').write(x)
print(x)
