# Keep PDFBox-Android reflection & font/cmap resources intact under R8
-keep class com.tom_roush.pdfbox.** { *; }
-dontwarn com.tom_roush.pdfbox.**
-dontwarn org.bouncycastle.**
-dontwarn java.awt.**
-dontwarn javax.xml.**

# Keep FlipPrint Android PrintService & Activity entrypoints
-keep class org.flipprint.flipprint.FlipPrintService { *; }
-keep class org.flipprint.flipprint.MainActivity { *; }
