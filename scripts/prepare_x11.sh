#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build android/vendor
if [[ ! -d build/x11-upstream/.git ]]; then
  git clone --depth 1 --branch v1.03.03 https://github.com/termux/termux-x11.git build/x11-upstream
fi
test "$(git -C build/x11-upstream rev-parse HEAD)" = 8560da9dcff85a97b63238f162474c1e9ef31824
if [[ ! -f build/official-x11.apk ]]; then
  curl -fLsS --retry 3 https://github.com/termux/termux-x11/releases/download/v1.03.03/termux-x11-default-release.apk -o build/official-x11.apk
fi
echo "9910c0a9e3712d4f0eb0770e5b1688945834b73f7984af884134cee9a47ada49  build/official-x11.apk" | shasum -a 256 -c -
python3 - <<'PY'
from pathlib import Path
import zipfile,shutil
src=Path('build/x11-upstream')
dst=Path('android/vendor')
for module in ('lorie','shell-loader/stub'):
    shutil.copytree(src/module,dst/module,dirs_exist_ok=True,ignore=shutil.ignore_patterns('cpp','build'))
def replace(file,old,new):
    p=dst/file
    s=p.read_text()
    assert old in s
    p.write_text(s.replace(old,new))
for module in ('lorie','shell-loader/stub'):
    replace(module+'/build.gradle','compileSdkVersion 34','compileSdkVersion 36')
p=dst/'lorie/build.gradle'
s=p.read_text()
s=s[:s.index('rootProject.subprojects')]+"def hostApplicationId = 'dev.linuxmobile.app'\n"+s[s.index('android {'):s.index('// Transaction codes')]
s='\n'.join(line for line in s.splitlines() if not any(key in line for key in ('externalNativeBuild','ndkVersion','packagingOptions')))
p.write_text(s.replace('2.5.0','2.4.20'))
replace('shell-loader/stub/build.gradle','1.11.0','1.10.0')
# Flutter requires extracted PRoot executables. Load the adjacent X11 JNI library.
p=dst/'lorie/src/main/java/com/termux/x11/CmdEntryPoint.java'
s=p.read_text()
p.write_text(s[:s.index('        String path = "lib/"',s.index('private static void initEntryPoint()'))]+
             '        System.load(System.getenv("LM_X11_LIBRARY"));\n    }\n}\n')
license_dir=dst/'lorie/src/main/assets/licenses'
license_dir.mkdir(parents=True,exist_ok=True)
shutil.copyfile(src/'LICENSE',license_dir/'Termux-X11.txt')
# These controls require the global keyboard service excluded by the host.
replace('lorie/src/main/java/com/termux/x11/LoriePreferences.java',
        '            setEnabled("dexMetaKeyCapture",',
        '            setVisible("enableAccessibilityService", false);\n'
        '            setVisible("enableAccessibilityServiceAutomatically", false);\n'
        '            setEnabled("dexMetaKeyCapture",')
p=dst/'lorie/src/main/AndroidManifest.xml'
s=p.read_text()
s=s[:s.index('            <intent-filter>')]+s[s.index('        </activity>'):]
p.write_text(s)
lib=dst/'lorie/src/main/jniLibs/arm64-v8a/libXlorie.so'
lib.parent.mkdir(parents=True,exist_ok=True)
with zipfile.ZipFile('build/official-x11.apk') as apk:
    lib.write_bytes(apk.read('lib/arm64-v8a/libXlorie.so'))
PY
