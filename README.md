<p align="center">
  <img src="docs/icon.png" width="120" alt="Patika ikonu">
</p>

<h1 align="center">Patika 🚶</h1>
<p align="center"><b>Eğimi hesaba katan, sana özel kalori hesaplayan yürüyüş takip uygulaması</b></p>

<p align="center">
  <a href="https://github.com/inanx12/yuruyus-uygulamasi/releases/latest/download/Patika.apk">
    <b>📲 APK'yı indir (Android)</b>
  </a>
</p>

<p align="center">
  <img src="docs/home_dark.png" width="200">
  <img src="docs/summary_dark.png" width="200">
  <img src="docs/home_light.png" width="200">
  <img src="docs/onboarding.png" width="200">
</p>

---

## Özellikler

| | |
|---|---|
| ⚡ **Anlık hız** | GPS Doppler hızıyla km/s, ortalama hız, maksimum hız, tempo (dk/km) |
| 🗺️ **Canlı rota** | OpenStreetMap üzerinde rotan; çizgi **eğime göre renklenir** (🔴 yokuş yukarı · 🟢 düz · 🔵 yokuş aşağı) |
| ⛰️ **Eğim algılama** | Anlık eğim yüzdesi, toplam tırmanış / iniş, yol tipi dağılımı, yükseklik profili grafiği. Telefonda **barometre** varsa onu kullanır (çok daha hassas) |
| 🔥 **Kişisel kalori** | Boy, kilo, yaş, cinsiyet + anlık hız + eğim → saniye saniye kalori. Toplam ve aktif kalori ayrı |
| ⏱️ **Süre** | Duraklat / devam et, ekran kapalıyken de takip (bildirimli arka plan servisi) |
| 🧠 **Yürüyüş algılama** | Başlatmayı unutursan ~3 dk içinde *"Yürüyüşe çıktın gibi görünüyor"* bildirimi. **Konum kullanmaz** (Google Activity Recognition + adım sayacı). "Başlat"a bastığında kaçırdığın dakikalar ve adımlar da eklenir |
| ⏸️ **Otomatik duraklat / bitir** | 20 sn durunca süre durur, yürüyünce devam eder. 3 dk durunca "bitireyim mi?" diye sorar, cevap yoksa 10. dk'da kaydeder |
| ❤️ **Health Connect** | Yürüyüşler (süre, mesafe, kalori, tırmanış, rota) **Samsung Health, Google Fit** ve diğer uygulamalara aktarılır; telefonun/saatin saydığı **günlük adım** ana sayfada görünür. Profil › Bağlantılar'dan açılır |
| 📊 **Günlük aktivite** | Ana sayfadaki adım kartına dokun: 00–24 saat saat **adım** ve **tahmini aktif kalori** sütunları; bir saate dokununca **10 dakikalık** ayrıntı. Adımlar Health Connect'ten (telefon, saat, Samsung Health); kalori adım uzunluğun ve kilonla, Patika yürüyüşlerinde hız ve eğimle hesaplanır. Son 30 gün |
| 🔥 **Seri** | Günlük hedefini (km, adım ya da biri yeter) tamamladıkça zincir uzar; hedefi geçtiğin an kutlama. **🛡️ Seri kalkanı:** 7 gün üst üste = 1 kalkan (en fazla 3), kaçırılan günü otomatik kurtarır. Kapatılabilir; kapatınca ilerleme silinmez |
| 🔔 **Hatırlatmalar** | Seçtiğin en fazla 3 saatte (gün gün ayarlanabilir) samimi bir dürtme. Mesaj o anki durumuna göre seçilir: serin, hedefe kalan km/adım, kendi yürüme hızınla kaç dakika süreceği, uzun ara verdiysen "seni özledik". **Akıllı susma:** hedef tamamsa, yürüyorsan, az önce yürüdüysen ya da 90 dk içinde zaten bildirim geldiyse sessiz kalır. Varsayılan kapalı |
| 💾 **Yedekle / geri yükle** | Tüm yürüyüşler, profil, ayarlar ve seri tek bir okunabilir **.json** dosyasına (Drive'a, bilgisayara…). Geri yüklerken **birleştir** (kopya oluşmaz) ya da **değiştir**. İsteğe bağlı **otomatik yedek**: her yürüyüşten sonra seçtiğin klasöre yazar, uygulama silinse bile kalır. Ayrıca Android'in Google yedeğine dahil. Profil › Yedekleme |
| 🏆 **Motivasyon** | Günlük hedef halkası, 🔥 gün serisi, son 7 gün grafiği, rekorlar, "≈ 1 simit yaktın 🥯" karşılıkları |
| 🌗 **Tema** | Açık, koyu ve sistem teması |
| 🔒 **Gizlilik** | Hesap yok, sunucu yok. Tüm veriler sadece telefonunda (uygulama içinde Profil › Gizlilik) |

## Telefona kurulum

1. Telefonundan **[Patika.apk](https://github.com/inanx12/yuruyus-uygulamasi/releases/latest/download/Patika.apk)** dosyasını indir.
2. Dosyayı aç. Android "bilinmeyen kaynak" uyarısı verirse tarayıcına **bu kaynaktan yüklemeye izin ver**.
3. Uygulamayı açınca konum iznine **"Uygulamayı kullanırken"** de, bildirim iznine de izin ver (ekran kapalıyken takip için).

> Her `git push` sonrası GitHub Actions yeni bir APK derleyip [Releases](https://github.com/inanx12/yuruyus-uygulamasi/releases) sayfasına koyar. Yeni sürüm eskisinin üstüne kurulur, geçmişin silinmez.

## Kalori nasıl hesaplanıyor? 🧪

Klasik "MET tablosu" yerine, her saniye hız ve eğime göre oksijen tüketimi hesaplanır:

```
Dinlenme  : Mifflin-St Jeor BMR  →  kişiye özel dinlenme VO₂ (boy, kilo, yaş, cinsiyet)
Düz/yokuş : ACSM yürüme denklemi  VO₂ = 0.1·S + 1.8·S·G    (S: m/dk, G: eğim)
İniş      : Minetti (2002) eğim-maliyet eğrisi ile ölçeklenmiş yatay maliyet
Koşu      : > 8 km/s'de ACSM koşu denklemi  VO₂ = 0.2·S + 0.9·S·G
Kalori    : 1 L O₂ ≈ 5 kcal
```

Örnek (75 kg, 21 yaş, 178 cm erkek, 5 km/s): düz yolda ~260 kcal/saat, %8 yokuşta ~530 kcal/saat (yokuş = 2 kat!).

**GPS gürültüsüne karşı:** 30 m'den kötü doğruluktaki noktalar atılır, dururken GPS titremesi mesafeye eklenmez, yükseklik yumuşatılır ve eğim en az 20-30 m'lik parçalar üzerinden hesaplanır.

## Geliştirme

Flutter ile yazıldı (iOS'a geçiş aynı kodla yapılabilir).

```bash
flutter pub get
flutter test          # kalori modeli + takip motoru testleri
flutter run           # bağlı telefonda çalıştır
flutter build apk     # APK derle
```

```
lib/
├── services/
│   ├── calorie_calculator.dart   # ACSM + Minetti + Mifflin-St Jeor
│   ├── walk_tracker.dart         # GPS, barometre, hız, eğim, filtreler
│   └── storage.dart
├── screens/                      # Bugün, Takip, Özet, Geçmiş, Profil
├── widgets/                      # Halka, grafikler, harita
└── theme.dart                    # Açık / koyu tema
```

### APK imzası hakkında

Bu repo herkese açık olduğu için, kolay kurulum adına GitHub APK'sının imza anahtarı (`android/app/patika-release.jks`) repoda duruyor. Bu anahtar **yalnızca** GitHub'dan elle kurulan test sürümleri içindir; Play Store'a asla bununla yükleme yapılmaz.

### Google Play

Play'e çıkış için gereken her şey [`docs/play-store/`](docs/play-store/README.md) klasöründe: kontrol listesi, mağaza metinleri, form cevapları ve görseller. GitHub **Settings → Secrets → Actions** altına `UPLOAD_KEYSTORE_BASE64`, `UPLOAD_KEYSTORE_PASSWORD`, `UPLOAD_KEY_ALIAS` eklenince CI, Play'e yüklenecek `.aab` dosyasını da üretir.

[Gizlilik politikası](https://inanx12.github.io/yuruyus-uygulamasi/privacy.html)

---

Harita verisi © [OpenStreetMap](https://www.openstreetmap.org/copyright) katkıcıları, koyu harita © [CARTO](https://carto.com/attributions).
