# R8 (release kod küçültücü) için koruma kuralları.
#
# WorkManager kendi veritabanını (Room) sınıf adıyla, yansıma (reflection)
# kullanarak oluşturur. R8 bu kurucu metodu "kullanılmıyor" sanıp silerse
# uygulama AÇILIRKEN çöker (v1.0.3 hatası).
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { <init>(); }

# WorkManager işçileri ve girdi birleştiricileri de adıyla oluşturulur.
-keep class * extends androidx.work.ListenableWorker {
    public <init>(android.content.Context, androidx.work.WorkerParameters);
}
-keep class * extends androidx.work.InputMerger { public <init>(); }

# Uygulamanın kendi Android kodu (bildirim, algılama, köprü) küçük; tamamen
# koruyalım ki manifest/yansıma ile çağrılan hiçbir şey kaybolmasın.
-keep class io.github.inanx12.patika.** { *; }

# Health Connect: kütüphane kendi kurallarıyla geliyor ama cihazda deneme
# imkânımız olmadan bir R8 sürprizi daha yaşamamak için tamamını koruyoruz
# (APK'ya etkisi yalnızca birkaç yüz KB).
-keep class androidx.health.connect.client.** { *; }
-keep class androidx.health.platform.client.** { *; }
