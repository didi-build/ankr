# Ankr's own classes are small: keep them whole and named, so a crash's stack trace
# (CrashLog, shown by the Test nudge) reads with real class names and line numbers.
-keep class build.didi.ankr.** { *; }
-keepattributes SourceFile,LineNumberTable
