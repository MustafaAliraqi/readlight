# R8 / ProGuard rules for Readlight release builds.
#
# google_mlkit_text_recognition references the optional Chinese, Devanagari,
# Japanese and Korean recognizer classes. Readlight only uses the bundled Latin
# recognizer, so those classes are intentionally absent from the app. Telling R8
# to ignore the references keeps the APK small instead of bundling four extra
# language models.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
