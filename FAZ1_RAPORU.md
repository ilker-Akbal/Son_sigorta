# Son Sigorta · Faz 1 teslimi

Godot 4.7.2, GDScript · 4 Aralık 2026

## Windows’ta çalıştırma

Paketli oyunu doğrudan açmak için PowerShell’de şu komutu çalıştır.

```powershell
& 'C:\Dev\Son_sigorta\build\windows\SonSigorta.exe'
```

Kaynak proje doğrudan `C:\Dev\Son_sigorta` kökündedir. Kaynakla çalışma, yeniden paketleme ve test komutları [README](README.md) dosyasındadır.

## İlk prestij ve batarya

1. Çınar’da fırın hattını aç, ilk 100 parayla **Jeneratör bobini** al. **Hat denemesi**nde apartman ve tramvayı birlikte besle. Kazandığın 100 parayla **Hazırlık tezgâhı** al.
2. **Akşam sözleşmesi**nde fırını erkenden çalıştır ve tramvaya kalkış penceresinde güç ver. Gerekirse **Tekrar dene** ile sözleşmeyi yeniden başlat. Bitirince **Şebeke devri**ni aç ve onayla.
3. Pazar Yeri’nde **Atölye**den 2 prestije batarya planını öğren. 100 taban gelirli ilk siparişten gelen 200 parayla bataryayı kur. Çınar’da tanıdığın hazırlık tezgâhının fiyatı Pazar Yeri’nde de 100 paradır.
4. Bataryayı boş saatte 24 E’ye kadar doldur. Üç hattı açık tut ve yoğun vardiyada **Destek** modunu kullan. Kalkış sırasında apartman 2, fırın 3 ve tramvay 4 güç alır. Üçü 6 saniye boyunca birlikte beslenince sonuçtan mahalleye dönebilirsin.

## Android oyun ekranında doğrulananlar

Akış, izole Pixel 8 emülatöründe (Android API 36, x86_64) imzalı debug APK ile tamamlandı. Bina ve hat kartı dokunuşları, vardiya düğmeleri ve onay ekranları kullanıldı.

- Çınar’ın ilk siparişi **100** ödedi. Bobin üretimi **5’ten 6’ya** çıkardı ve hat denemesinde apartmanla tramvay birlikte beslendi. Tezgâh akşam siparişini **14 saniyeden 9 saniyeye** indirdi. Tramvay kapalıyken sonuç ekranı kaçan hedefi ve **0 ödeme**yi gösterdi. Tekrarda 9 talebe karşı 6 güç varken fırının hat uyarısı ve alternatif anahtarlama etkisi görüldü. Sözleşme tamamlanınca kasa **160** oldu. [İlk sipariş](.local/evidence/07-cinar-first-payment.png) · [Kayıp vardiya](.local/evidence/15-cinar-evening-retry.png) · [Hat yükü](.local/evidence/16-cinar-overload.png)
- Devir önizlemesinden vazgeçince kayıt aynı kaldı. Onay düğmesine iki kez art arda dokunulduğunda Pazar Yeri **0 kasa, +2 toplam ve +2 harcanabilir prestij** ile bir kez açıldı. Çınar’ın bitiş kaydı, dil ve ayarlar korundu. [Devir ekranı](.local/evidence/18-transfer-preview-tr.png)
- Plan alındıktan sonra **2 toplam prestij, 0 harcanabilir prestij ve ×2,00 gelir** görüldü. 100 taban gelirli sipariş **200** ödedi. Fiziksel bataryanın 200 paralık ayrı kurulumu boş bataryayla başladı. [Plan onayı](.local/evidence/21-market-plan-confirm-tr.png) · [200 ödeme](.local/evidence/23-market-first-payment.png) · [Kurulum onayı](.local/evidence/24-market-install-confirm-tr.png)
- Boş batarya yoğunlukta **0** ek güç verdi, 9 talebin **6’sı** karşılandı. Tam şarj sonrası **6 + 3 = 9 güç** ile üç hat **6 saniye** beslendi. Depo **24 E’den 6 E’ye** indi ve vardiya **300** ödedi. Sonuçtan mahalleye dönüldü. [Boş batarya](.local/evidence/26-market-empty-6-of-9.png) · [Canlı 9 güç](.local/evidence/28-market-9-power-live.png) · [Sonuç](.local/evidence/31-market-success.png)
- Android ana ekranına geçildiğinde ilk sipariş **2/6 saniyede** kaldı. Dört saniye sonra dönüşte vardiya aynı ilerlemedeydi. Pazar vardiyası **14. saniyede, 2/6 ortak besleme ve 18 E** ile kapatılıp yeniden başlatıldı. Hatlar, kalkış penceresi ve batarya **Destek** modu kayıttan geldi. Sipariş ve devir ödülleri yeniden eklenmedi. [Yeniden açılış](.local/evidence/29-market-cold-continue.png)
- 1080×2400 ve 1080×1920 dikey görünümler kontrol edildi. Türkçe ve İngilizce ana menüleri ve mahalle ekranları okundu. Devir ve satın alma ekranlarında fiyat veya puan, sonuç ve onay düğmeleri görünür durumdaydı. Kısa ekranda İngilizce ek sipariş **200** daha ödedi ve yoğun saat sonucu yeniden açılabildi. [Türkçe mahalle](.local/evidence/35-market-tr-16x9.png) · [İngilizce ana menü](.local/evidence/37-menu-en-16x9.png) · [İngilizce mahalle](.local/evidence/38-market-en-16x9.png) · [İngilizce satın alma](.local/evidence/40-purchase-confirm-en-16x9.png)

## Simülasyon ve kayıt doğrulaması

| Toplam prestij | Gelir çarpanı | 100 taban ödeme |
| --- | --- | --- |
| 0 | ×1,00 | 100 |
| 2 | ×2,00 | 200 |
| 5 | ×3,50 | 350 |

Tüm siparişler aynı tam sayı hesabını kullanır. Yarım para üst tam sayıya yuvarlanır. Üretim, enerji ve devir puanı kendi değerleriyle hesaplanır. Simülasyon, aynı başlangıç ve komutlarla aynı sonuca ulaştı. Boşalan bataryanın katkısı sıfıra düştü. Şarj ve deşarj aynı adımda gerçekleşmedi.

Geçici kayıt yazımı engellendiğinde hem satın alma hem devir önceki bakiyeyi ve sahipliği birlikte korudu. Son kayıt yuvası kesik bırakıldığında önceki sağlam kayıt açıldı. **2 toplam prestij ve 300 kasa** tekrar yüklenirken ödüller tekrarlanmadı. [Simülasyon senaryosu](tests/phase1.gd) · [Yerel test çıktısı](.local/evidence/simulation.log)

## Paketler ve platform kapsamı

| Paket | Kesin yol | Çalıştırma |
| --- | --- | --- |
| Windows x64 | `C:\Dev\Son_sigorta\build\windows\SonSigorta.exe` | Headless açılış ve ayrı Windows masaüstünde OpenGL görüntüsü doğrulandı. Paketli oyunda fare tıklamasıyla yeni oyun ve ilk 100 ödeme görüldü. |
| Android debug · arm64-v8a ve x86_64 | `C:\Dev\Son_sigorta\build\android\SonSigorta-debug.apk` | APK imzası doğrulandı. API 36 x86_64 emülatörüne kuruldu ve dokunarak oynandı. |

Windows denemeleri izole kayıt dizinlerinde yapıldı ve paket çıkış kodu 0 ile kapandı. Android denemeleri ayrı bir emülatör profiline kaydedildi. [Windows ana menü görüntüsü](.local/evidence/windows-render/menu00000011.png) · [Headless açılış kaydı](.local/evidence/windows-start.log)

Pixel 8 kontrolünde emülatörün ana makine GPU’su kullanıldı. SwiftShader yapılandırmasında Godot 4.7.2’nin GLES shader bağlama hatası görüldü. [Godot sorun kaydı](https://github.com/godotengine/godot/issues/109550)

iOS için dikey düzen, güvenli alan payı ve dokunmatik giriş hazır. Bu fazda iOS paketi üretilmedi ve macOS/Xcode doğrulaması yapılmadı. Fiziksel telefon, düşük performans ve gerçek oyuncu ölçümleri yol haritasındaki sonraki fazlarda ele alınacak.

## Faz 2 başlangıcı

Pazar Yeri yoğun saatten sonra açık kalır. Oyuncu hatları ve bataryayı yönetebilir, atölyeden ek sipariş alabilir ve kayıttan geri dönebilir. Faz 2, çalışan Pazar Yeri simülasyonuna ileri sözleşme, hat başına kapasite ve ikinci trafoyu ekleyecek. İkinci devir ve İskele bu aşamanın devamıdır. [Yol haritası](ROADMAP.md)
