# Sets the Kotlin Gradle plugin to 1.9.22 so plugins like receive_sharing_intent compile.
import os, re
for g in ["android/settings.gradle", "android/settings.gradle.kts", "android/build.gradle"]:
    if os.path.exists(g):
        t = open(g).read()
        t = re.sub(r'(org\.jetbrains\.kotlin\.android"\)?\s+version\s+")[0-9.]+', r'\g<1>1.9.22', t)
        t = re.sub(r"(ext\.kotlin_version\s*=\s*')[0-9.]+", r"\g<1>1.9.22", t)
        open(g, "w").write(t)
        print(g, re.findall(r'.*kotlin.*version.*', t))
