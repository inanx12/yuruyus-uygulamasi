# Play Console → "Uygulama içeriği" formları

Gerekçe metinleri **İngilizce** yazıldı: inceleme ekibi bunları okuyor ve İngilizce metin
daha az geri dönüş alıyor. Hepsi uygulamanın **şu anki** davranışına göre yazıldı. Özellik
değişirse buradaki metni de güncelle.

---

## 1. Gizlilik politikası
`https://inanx12.github.io/yuruyus-uygulamasi/privacy.html`

## 2. Uygulama erişimi (App access)
**"Tüm işlevler özel erişim gerektirmeden kullanılabilir"**: giriş veya hesap yok.

## 3. Reklamlar
**Hayır**, uygulamada reklam yok.

## 4. İçerik derecelendirmesi (IARC anketi)
- Kategori: **"Diğer tüm uygulama türleri"** (oyun değil)
- Şiddet, cinsellik, küfür, kumar, uyuşturucu: **hepsi Hayır**
- Kullanıcılar birbiriyle etkileşiyor / içerik paylaşıyor mu: **Hayır**
- Kullanıcının fiziksel konumu **diğer kullanıcılarla** paylaşılıyor mu: **Hayır**
  (konum hiçbir kullanıcıyla paylaşılmaz)
- Dijital ürün satın alma: **Hayır**

Beklenen sonuç: 3+ / Herkes.

## 5. Hedef kitle
- Yaş grupları: **13–15, 16–17, 18 ve üzeri**. 13 yaş altını **seçme**: seçersen Aileler
  politikası devreye girer, bu da ek SDK ve içerik kısıtları demek.
- Uygulama çocukların ilgisini çekebilir mi: **Hayır**

## 6. Haber uygulaması / Devlet uygulaması / Finansal özellikler
Hepsi **Hayır** / "bu özelliklerin hiçbiri yok".

## 7. Sağlık uygulamaları beyanı (Health apps declaration)
Seçilecek özellik: **Activity and fitness** (aktivite ve fitness takibi).
Tıbbi, klinik veya ruh sağlığı özelliği **yok**: başka bir kutu işaretleme.

---

## 8. Veri güvenliği (Data safety)

### Kısa mantık
Play'e göre "toplama" (collection), verinin **telefondan çıkıp** geliştiriciye veya üçüncü
tarafa gitmesi demek. Patika'da yalnızca telefonda işlenen veriler (GPS rotası, profil,
Health Connect, aktivite) **toplanmış sayılmaz**.

Telefondan çıkan tek şey **harita karolarının istekleri**. Kayıt sırasında harita senin
etrafında durduğu için bu istekler OpenStreetMap ve CARTO sunucularına **yaklaşık bölgeni**
ve IP adresini gösterir. Bunu gizlemek yerine dürüstçe beyan etmeni öneririm. Beyan
edilmemiş bir veri akışı, ret ya da sonradan kaldırma sebebi olabilir.

### Cevaplar
| Soru | Cevap |
|---|---|
| Uygulamanız gerekli kullanıcı veri türlerinden herhangi birini topluyor veya paylaşıyor mu? | **Evet** |
| Toplanan tüm kullanıcı verileri aktarım sırasında şifreleniyor mu? | **Evet** (HTTPS) |
| Kullanıcıların verilerinin silinmesini istemesi için bir yol sağlıyor musunuz? | Console'un sunduğu seçeneklerden, verinin **sunucuda saklanmadığını / kısa süreli işlendiğini** anlatanı seç. Hesap olmadığı için silme bağlantısı zorunlu değil. |
| Hesap oluşturma | **Uygulama hesap oluşturmaya izin vermiyor** |

**Veri türleri:** yalnızca şu bir tane:

| Veri türü | Toplanıyor | Paylaşılıyor | Kısa süreli işleniyor | Zorunlu mu | Amaç |
|---|---|---|---|---|---|
| Konum → **Yaklaşık konum** | Evet | Hayır* | **Evet** | Zorunlu | Uygulama işlevselliği |

\* Harita sunucuları karoları **bizim adımıza** sunan servis sağlayıcılar. Play'in
tanımına göre servis sağlayıcıya aktarım "paylaşım" sayılmaz.

**Beyan edilmeyenler (telefondan çıkmadıkları için):** hassas konum, ad, sağlık ve fitness
verileri, fiziksel aktivite, uygulama etkinliği, cihaz kimlikleri.

- Kullanıcının kendi başlattığı **yedek dosyası**: dosyayı nereye kaydedeceğini kullanıcı
  seçer, geliştiriciye gitmez.
- **Android Otomatik Yedekleme**: Android'in kendi özelliği, geliştirici erişemez.

> Daha temkinli seçenek: "Paylaşılıyor"u da **Evet** yapmak. Mağazada "konum üçüncü
> taraflarla paylaşılabilir" yazar, bu da kullanıcıyı gereksiz korkutur. Ben yukarıdaki
> cevabı öneriyorum.

---

## 9. Health Connect izin beyanı
Play Console → Uygulama içeriği → **Health Connect** (ya da "Sağlık izinleri").
İstenen her izin için bir gerekçe girilir.

**Genel kullanım (core use case):**
```
Patika is a walking/fitness tracker. It records walks with GPS (duration, distance, speed, elevation, route) and estimates calories from the user's profile, speed and slope. With the user's consent it writes each recorded walk to Health Connect so it appears in the user's other fitness apps, and reads step counts to show the user's daily and hourly steps inside the app. Health Connect data never leaves the device and is not used for advertising.
```

| İzin | Gerekçe |
|---|---|
| `WRITE_EXERCISE` | `Each walk recorded in Patika is written as an exercise session (walking) so the user's walks are available in other fitness apps.` |
| `WRITE_EXERCISE_ROUTE` | `If the user allows it, the GPS route of a recorded walk is attached to its exercise session so other apps can show the walk on a map.` |
| `WRITE_DISTANCE` | `The distance of each recorded walk, measured by GPS, is written with the exercise session.` |
| `WRITE_ACTIVE_CALORIES_BURNED` | `Patika estimates active calories for each walk from the user's weight, speed and slope and writes them with the session.` |
| `WRITE_TOTAL_CALORIES_BURNED` | `Total calories (active + resting during the walk) estimated by Patika are written with the session.` |
| `WRITE_ELEVATION_GAINED` | `Elevation gained during a walk, measured by GPS or the barometer, is written with the session.` |
| `READ_STEPS` | `Step counts from the phone or a connected watch are read to show the user's daily step total, an hourly/10-minute activity chart and progress toward a step goal in the app and in the user's own reminder notifications. Steps are only displayed on the device.` |

> Uygulamanın Health Connect izin ekranındaki "gizlilik politikası" bağlantısı
> (`ACTION_SHOW_PERMISSIONS_RATIONALE`) uygulama içindeki Gizlilik ekranını açıyor. Bu
> zaten hazır.

---

## 10. Ön plan hizmeti (foreground service) beyanı
Play Console → Uygulama içeriği → **Ön plan hizmeti izinleri**.
Hizmet türü: **Konum (`FOREGROUND_SERVICE_LOCATION`)**

**Uygulamanız bu izni neden kullanıyor? (görev açıklaması):**
```
Patika records a walk that the user explicitly starts by tapping "Start". While the walk is being recorded, a foreground service with a persistent notification keeps receiving GPS location so that distance, speed, route and elevation stay accurate when the screen is off or the phone is in a pocket. The service stops as soon as the user finishes or discards the walk. The app does not request background location ("Allow all the time").
```

**Görev ertelenir veya kesintiye uğrarsa kullanıcıya etkisi:**
```
If the service were stopped or deferred, the walk recording would stop as soon as the user locks the phone: the route would have gaps, and distance, duration, speed and calorie values for the walk would be wrong. The user expects the recording to continue until they tap Finish.
```

**Video bağlantısı:** YouTube'a **liste dışı (unlisted)** yükle. 30–60 sn, telefonun ekran
kaydıyla:
1. Patika'yı aç → **Başla**'ya bas.
2. Konum izni penceresinde **"Uygulamayı kullanırken"** seç (ilk kurulumda görünür).
3. Bildirim çubuğunu aşağı çek → "yürüyüş kaydediliyor" bildirimini göster.
4. Ekranı kilitle, birkaç saniye yürü, kilidi aç. Süre ve mesafenin arttığını göster.
5. **Bitir**'e basılı tut → özet ekranı → bildirimin kaybolduğunu göster.

---

## 11. Diğer izinler (beyan gerekmez, bilgi için)
| İzin | Neden |
|---|---|
| `ACTIVITY_RECOGNITION` | İsteğe bağlı yürüyüş algılama. Play beyanı gerekmez, çalışma anında izin istenir |
| `POST_NOTIFICATIONS` | Kayıt bildirimi, hatırlatmalar |
| `RECEIVE_BOOT_COMPLETED` | Telefon yeniden başlayınca hatırlatma ve algılamayı tekrar kurmak |
| `INTERNET` | Yalnızca harita karoları |
| `WAKE_LOCK` | Kayıt sırasında konum servisinin uyumaması |

Arka plan konumu (`ACCESS_BACKGROUND_LOCATION`) **istenmiyor**, o yüzden zorlu "arka plan
konum" beyanı **yok** 🎉
