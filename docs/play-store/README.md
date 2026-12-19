# Patika → Google Play yol haritası 🚀

Bu klasör Play Console'a kopyala-yapıştır yapılacak her şeyi içerir.

| Dosya | İçerik |
|---|---|
| `README.md` | Bu kontrol listesi + yükleme anahtarı kurulumu |
| `listing.md` | Mağaza adı, kısa/uzun açıklama (TR + EN), kategori, görseller |
| `forms.md` | Veri güvenliği, Health Connect, ön plan hizmeti, içerik derecelendirme, hedef kitle |
| `graphics/` | Öne çıkan görsel (1024×500) ve telefon ekran görüntüleri (1080×1920) |

Gizlilik politikası: `docs/privacy.html` → GitHub Pages açılınca
**https://inanx12.github.io/yuruyus-uygulamasi/privacy.html**

---

## Kontrol listesi (sırasıyla)

### 1. Hesap ve kimlik (yalnızca sen yapabilirsin)
- [ ] [Play Console](https://play.google.com/console) → **Kişisel** geliştirici hesabı aç, $25 öde.
- [ ] Kimlik doğrulamasını tamamla (kimlik + adres). Birkaç gün sürebilir.
- [ ] Geliştirici e-postası mağazada **herkese açık** görünür. Kişisel adresin yerine
      ayrı bir adres açman önerilir (ör. `patika.destek@…`).
- [ ] Android cihaz doğrulaması: Play Console, hesabı bir Android telefonda Play Console
      uygulamasıyla doğrulamanı isteyebilir.

### 2. Yükleme (upload) anahtarı — yalnızca sen
Play'e giden paket, repodaki **herkese açık** `patika-release.jks` ile **imzalanmaz**.
Bunun için yalnızca sende duracak ayrı bir anahtar gerekir. Google, uygulamayı
kullanıcılara kendi "Play App Signing" anahtarıyla imzalar; seninki sadece "bu paketi ben
yükledim" kanıtıdır. Kaybedersen Play Console'dan sıfırlatılabilir ama uğraştırır, o yüzden
**yedekle** (ör. şifreli bir USB'ye ve parola yöneticisine).

**Windows (PowerShell)** — Android Studio'nun JDK'sındaki `keytool` ile:
```powershell
& "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -genkeypair -v `
  -keystore patika-upload.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000
# Base64'e çevirip panoya kopyala:
[Convert]::ToBase64String([IO.File]::ReadAllBytes("patika-upload.jks")) | Set-Clipboard
```

**Linux / macOS:**
```bash
keytool -genkeypair -v -keystore patika-upload.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000
base64 -w0 patika-upload.jks   # macOS: base64 -i patika-upload.jks
```

Sonra GitHub → repo → **Settings → Secrets and variables → Actions → New repository secret**:

| Secret adı | Değer |
|---|---|
| `UPLOAD_KEYSTORE_BASE64` | Yukarıda kopyaladığın base64 metni |
| `UPLOAD_KEYSTORE_PASSWORD` | Anahtarı oluştururken verdiğin parola |
| `UPLOAD_KEY_ALIAS` | `upload` |

> ⚠️ Parolayı ve `.jks` dosyasını **asla** repoya, sohbete veya bir issue'ya yapıştırma.
> `.jks` dosyasını repo klasörünün **dışında** tut.

Bundan sonra her push'ta CI, APK'nın yanında **`Patika-play-aab`** adlı bir artifact
üretir (Actions → ilgili çalışma → Artifacts). Play'e yüklenecek dosya o `.aab`.
Secret'lar yoksa bu adım sessizce atlanır, APK eskisi gibi çıkar.

### 3. GitHub Pages (gizlilik politikası için)
- [ ] Repo → **Settings → Pages → Build and deployment → Source: Deploy from a branch**
- [ ] Branch: `claude/youthful-meitner-9v6bm2`, klasör: `/docs` → Save
- [ ] 1-2 dakika sonra `https://inanx12.github.io/yuruyus-uygulamasi/privacy.html` açılmalı.

### 4. Uygulamayı oluştur
- [ ] Play Console → **Uygulama oluştur** → ad: `listing.md`'deki ad, dil: Türkçe,
      Uygulama, Ücretsiz.
- [ ] **Uygulama içeriği** bölümündeki tüm formlar → `forms.md`
- [ ] **Ana mağaza girişi** → `listing.md` + `graphics/`

### 5. Kapalı test: 12 kişi × 14 gün (yeni kişisel hesaplar için zorunlu)
- [ ] **Test → Kapalı test** → yeni kanal → `.aab`'yi yükle.
- [ ] Test edenleri bir Google Grubu ya da e-posta listesiyle ekle. **En az 12 kişi,
      14 gün kesintisiz** katılmış olmalı. Garanti için 15-20 kişi topla; biri çıkarsa
      sayaç bozulmasın.
- [ ] Testçiler katılım linkinden "tester ol" deyip uygulamayı **Play'den** kurmalı.
- [ ] Bu sürede birkaç güncelleme yayınlayıp geri bildirimleri işle. Google, başvuruda
      "test sırasında ne öğrendin / neyi düzelttin" diye soruyor.
- [ ] 14 gün dolunca **Panel → Üretime erişim başvurusu**. İnceleme ~1 hafta.

> Not: Dahili test (internal testing) bu 14 güne **sayılmaz**; kapalı test olmalı.

### 6. Mevcut kullanıcıların geçişi (sen + testçiler)
Play'den gelen sürüm Google'ın anahtarıyla imzalı olduğu için GitHub APK'sının **üstüne
kurulamaz**. Geçiş: Patika → Profil → **Yedekle** → eski uygulamayı kaldır → Play'den kur →
ilk açılışta **Yedekten geri yükle**.

---

## Neden repodaki anahtar Play'e gitmiyor?
`patika-release.jks` ve parolası herkese açık. Herkes onunla "Patika" imzalı bir APK
üretebilir. Bu, GitHub'dan elle kurulan test sürümleri için kabul edilebilir bir kolaylıktı.
Ama Play'deki uygulamanın kimliği bu anahtara bağlanırsa, kötü niyetli biri birebir aynı
imzalı sahte güncelleme dağıtabilir.

**2027 notu:** Google, Play dışından kurulan uygulamalar için de geliştirici doğrulamasını
bütün ülkelere yayıyor. Bu herkese açık anahtarı **asla** kimliğine kayıtlı anahtar olarak
bildirme. Play'e çıktıktan sonra GitHub APK'larını ya bırakmak ya da gizli bir anahtara
geçirmek en temiz yol.
