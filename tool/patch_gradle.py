"""Patches the app's generated android/app/build.gradle.kts (CI, after
flutter create) for flutter_local_notifications: core library desugaring
and compileSdk 37. Fails loudly when the generated file changes shape."""
import re
import sys

path = sys.argv[1]
s = open(path, encoding="utf-8").read()
s, n = re.subn(r"compileSdk = [^\n]+", "compileSdk = 37", s, count=1)
assert n == 1, "compileSdk line not found"
assert "compileOptions {" in s, "compileOptions block not found"
s = s.replace("compileOptions {", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", 1)
s += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
open(path, "w", encoding="utf-8").write(s)
print("patched", path)
