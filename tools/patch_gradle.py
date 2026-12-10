#!/usr/bin/env python3
"""Patches the generated android/app/build.gradle(.kts).

  --app-id ID   fail the build if applicationId is not exactly ID (guards the package name)
  --sign        sign the release build with android/key.properties (fixed keystore from GitHub Secrets)
Always disables R8 minify/shrink (flutter_secure_storage/Tink 'missing classes' error).
"""
import os
import re
import sys

args = sys.argv[1:]
sign = '--sign' in args
app_id = args[args.index('--app-id') + 1] if '--app-id' in args else None

g, k = 'android/app/build.gradle', 'android/app/build.gradle.kts'
if os.path.exists(g):
    path, kts = g, False
elif os.path.exists(k):
    path, kts = k, True
else:
    sys.exit('ERROR: android/app/build.gradle(.kts) not found')

s = open(path, encoding='utf-8').read()

m = re.search(r'applicationId\s*=?\s*["\']([^"\']+)["\']', s)
if app_id and (not m or m.group(1) != app_id):
    sys.exit('ERROR: applicationId is %r but %r is required. Refusing to build.' % (m.group(1) if m else None, app_id))

if sign:
    if kts:
        s = 'import java.util.Properties\nimport java.io.FileInputStream\n' + s
        decl = ('val keystoreProperties = Properties()\n'
                'val keystorePropertiesFile = rootProject.file("key.properties")\n'
                'if (keystorePropertiesFile.exists()) { keystoreProperties.load(FileInputStream(keystorePropertiesFile)) }\n\n')
        block = ('    signingConfigs {\n        create("release") {\n'
                 '            keyAlias = keystoreProperties["keyAlias"] as String\n'
                 '            keyPassword = keystoreProperties["keyPassword"] as String\n'
                 '            storeFile = file(keystoreProperties["storeFile"] as String)\n'
                 '            storePassword = keystoreProperties["storePassword"] as String\n'
                 '        }\n    }\n\n')
        s, n1 = re.subn(r'\nandroid\s*\{', lambda _: '\n' + decl + 'android {', s, count=1)
        s, n2 = re.subn(r'\n(\s*)buildTypes\s*\{', lambda mm: '\n' + block + mm.group(1) + 'buildTypes {', s, count=1)
        s, n3 = re.subn(r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)', 'signingConfig = signingConfigs.getByName("release")', s)
    else:
        decl = ("def keystoreProperties = new Properties()\n"
                "def keystorePropertiesFile = rootProject.file('key.properties')\n"
                "if (keystorePropertiesFile.exists()) {\n"
                "    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))\n"
                "}\n\n")
        block = ("    signingConfigs {\n        release {\n"
                 "            keyAlias keystoreProperties['keyAlias']\n"
                 "            keyPassword keystoreProperties['keyPassword']\n"
                 "            storeFile keystoreProperties['storeFile'] ? file(keystoreProperties['storeFile']) : null\n"
                 "            storePassword keystoreProperties['storePassword']\n"
                 "        }\n    }\n\n")
        s, n1 = re.subn(r'\nandroid\s*\{', lambda _: '\n' + decl + 'android {', s, count=1)
        s, n2 = re.subn(r'\n(\s*)buildTypes\s*\{', lambda mm: '\n' + block + mm.group(1) + 'buildTypes {', s, count=1)
        s, n3 = re.subn(r'signingConfig\s*=?\s*signingConfigs\.debug', 'signingConfig signingConfigs.release', s)
    if not (n1 and n2 and n3):
        sys.exit('ERROR: could not apply release signing to %s (android=%s buildTypes=%s signingConfig=%s)' % (path, n1, n2, n3))

if 'minifyEnabled' not in s and 'isMinifyEnabled' not in s:
    if kts:
        add = '            isMinifyEnabled = false\n            isShrinkResources = false\n'
        pat = r'(signingConfig\s*=\s*signingConfigs[^\n]*\n)'
    else:
        add = '            minifyEnabled false\n            shrinkResources false\n'
        pat = r'(signingConfig\s+signingConfigs\.[A-Za-z]+[^\n]*\n)'
    s, n = re.subn(pat, lambda mm: mm.group(1) + add, s, count=1)
    if not n:
        sys.exit('ERROR: could not disable minify in %s' % path)

open(path, 'w', encoding='utf-8').write(s)
print('patched %s (sign=%s, applicationId=%s)' % (path, sign, m.group(1) if m else '?'))
