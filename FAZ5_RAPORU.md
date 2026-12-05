# Son Sigorta · Faz 5 teslimi

5 Aralık 2026 · Godot 4.7.2 · Android 0.5.0 (kod 5)

**Teknik çalışma tamamlandı, oyuncu testi paketi hazır, gerçek oturumlar bekleniyor.** Gerçek katılımcı sayısı **0**. Referans süreleri paketli Windows otomasyonuna, ekonomi senaryoları simülasyon ve paketli oyuna, Android kare süreleri Pixel 8 emülatörüne aittir.

Faz 4 APK’sı ve EXE’si yeni paket alınmadan önce arşivlendi. Önceki APK SHA-256 değeri `4F43B3D9360384498292813B2DBB2F2C3585FADFAE0655F7C51C7FFF47CC7237`. Oyuncuya verilecek ZIP içinde başlangıç yönergesi, iki platformun oyunu, doldurulabilir PDF ve düzenlenebilir metin formu var. [Faz 4 APK arşivi](.local/phase5/legacy/SonSigorta-Faz4-0.4.0.apk) · [Faz 4 Windows arşivi](.local/phase5/legacy/SonSigorta-Faz4-0.4.0.exe) · [Oyuncu ZIP’i](build/playtest/SonSigorta-Faz5-Oyuncu-Testi.zip)

## Temiz profilden referans rota

Kronometre **Yeni Oyun** tıklamasıyla başladı. Normal şalter, Atölye, vardiya ve devir ekranları kullanıldı. Onay düğmesinin tıklanması ve +2 prestijin kayda geçmesi ayrı olaylar olarak işlendi. Önceki ve yeni rota aynı satın almaları, şalterleri ve vardiyaları kullandı. Her sonuç en yeni iki yuvalı kayıttan okundu.

| Olay | Faz 4 | Faz 5 | Bitirilen / kaybedilen / tekrar |
| --- | ---: | ---: | --- |
| İlk anlamlı eylem · fırın şalteri | 0,16 sn | 0,16 sn | 0 / 0 / 0 |
| Çınar ilk 100 ödeme | 6,01 sn | 6,03 sn | 1 / 0 / 0 |
| İlk yerel yükseltme · jeneratör bobini | 6,73 sn | 6,74 sn | 1 / 0 / 0 |
| Çınar finali bitti ve ilk devir hakkı açıldı | 35,78 sn | 35,73 sn | 3 / 0 / 0 |
| Devir önizlemesi açıldı | 35,81 sn | 35,76 sn | 3 / 0 / 0 |
| Devir onayına tıklandı | 36,01 sn | 35,95 sn | 3 / 0 / 0 |
| İlk +2 prestij ve Pazar açılışı kayda geçti | 36,14 sn | 36,07 sn | 3 / 0 / 0 |
| Pazar ilk 200 ödeme | 42,04 sn | 41,95 sn | 4 / 0 / 0 |
| Pazar bataryası kuruldu | 43,04 sn | 42,95 sn | 4 / 0 / 0 |
| Batarya ilk kez 3 güç sağladı ve görev hedefini ilerletti | 64,88 sn | **64,76 sn** | 4 / 0 / 0 |
| Batarya ile ilk vardiya bitti | 69,85 sn | 69,76 sn | 5 / 0 / 0 |

Yoğun saat iki pakette de **+300** ve **6 E** ile tamamlandı. Her sürüm için bir tam otomasyon koşusu yapıldı. Referans rota farkı yaklaşık **0,13 sn** ve girdi/kayıt örnekleme süresine yakın. [Faz 4 zaman günlüğü](.local/phase5/evidence/tempo-v04.json) · [Faz 5 zaman günlüğü](.local/phase5/evidence/tempo-v05.json)

Çınar’da üç işin simülasyon süreleri **6 + 10 + 18 = 34 sn**. Hat denemesinde kalkış için **5 sn**, Akşam sözleşmesinde ekmek bitişiyle tramvay arasındaki **2 sn** hedef ilerlemeden geçti. İlk batarya faydasına kadar Pazar’ın 6 sn siparişi, 8 sn şarjı ve yoğun saatin ilk 13 sn’siyle toplam **61 simülasyon saniyesi** geçti. Burada **19 sn** zamanlanmış yük beklemesi ve **8 sn** şarj ayrı izlenir. Pazar’da tramvay 12. saniyede talep oluşturdu, sonraki adım ilk ortak ilerlemeyi yazdı. Yoğun saatin tamamına kadar toplam **66 simülasyon saniyesi** geçti.

Otomasyonda karar ekranları için insan düşünme süresi ölçülmedi. Örneğin Faz 4 devir önizlemesi ile onay arasında **0,20 sn** geçti. Bu, ekranı bulma ve girdi gönderme süresidir. Duvar saati ile simülasyon farkı giriş, ekran, onay ve kayıt gözleme gecikmelerini içerir. Referans rotada arka plan süresi **0 sn**.

## Ekonomi ve tekrarın nedeni

| Mahalle | A · Doğrudan rota | B · Geçerli harcama veya farklı kurulum sırası | C · Bir kayıp ve düzeltilen tekrar |
| --- | --- | --- | --- |
| Pazar | İlk sipariş **200**. Batarya planı **2 puan**, kurulum **200**, son kasa **0**. Ek iş **0**. | Hazırlık tezgâhı **100**, kasa **100** ve açık **100**. Bir ek ekmek siparişi **3 sn / +200**. Kurulum sonrası **100** kalır. | Batarya beklemedeyken yoğun saat başarısız. Kasa aynı. Destek ile bir tekrar **+300, 6 E**. Ek gelir işi **0**. |
| İskele | İlk sipariş **350**, trafo planı **3 puan**, kurulum **300**, kasa **50**. Yükleme **+560**, yerel batarya **200**, kasada **410**. Ek iş **0**. | Belge tezgâhı **120**, kasa **230** ve trafo açığı **70**. Bir ek yük siparişi **5 sn / +350**, trafo sonrası **280**, yükleme ve batarya sonrası **640**. | İki yan iş ile feribot için enerji yetmedi. Şarj ve buz seçimiyle bir tekrar **+875, 4 E**. Ek ekipman **0**. |
| Sanayi | İlk sipariş **550**. Pano planı **4 puan**, pano **50**, trafo **300**, batarya **200**. Son kasa **0**, ek iş **0**. Üretim denemesi **+440**. | Trafo ve batarya önce, pano sonra. **550** üç kuruluma da yetti. Ek iş **0**. | 0/4 planı süreyi kaçırdı ve ödeme **0**. 0/2 ile bir tekrar **6 sn, 6 E, +1.100**, rezerv **18 E**. Ek gelir işi **0**. |

Doğrudan rotada üç kurulum aşamasında da zorunlu ek iş sayısı **0**. Erken yapılan iki geçerli yan harcamanın her biri **bir ek gelir işi** gerektiriyor. Kayıp senaryolarında tekrar sayısı **1** ve yeni donanım maliyeti **0**. Feribot teklifi değiştirmek veya başka bir Sanayi planını denemek oyuncunun seçimi. Prestij çarpanları **×2,00**, **×3,50**, **×5,50** ve kazanılmış planlar aynı koşullarla kullanılıyor. [Ekonomi ve arayüz testi](.local/phase5/evidence/phase5-regression.log)

Pazar’da tezgâh alımından sonraki **aynı 100 paralık kayıt** iki pakette açıldı. Faz 4 ana eylemi kilitliyken ek sipariş Atölye’den **iki tıklamayla** başlatıldı. Faz 5 görev kartı **100 para açık** ve **+200 gelir** bilgisini gösterip ek siparişi ana ekranda **tek tıklamayla** açıyor. Sipariş **3 sn** ve **+200**. Kurulum fiyatları ve tamamlanması gereken iş sayısı her iki ölçümde aynı. [Önceki görev kartı](.local/phase5/evidence/economy-market-v04-blocked-100-of-200.png) · [Yeni görev kartı](.local/phase5/evidence/economy-market-v05-cash-gap-and-order.png) · [Android’de +200 sonucu](.local/phase5/evidence/economy-market-v05-android-side-paid.png) · [Faz 4 adım sayısı](.local/phase5/evidence/economy-side-v04.json) · [Faz 5 adım sayısı](.local/phase5/evidence/economy-side-v05.json)

## Kare süresi ölçüm düzeni

Her sahne ve sürüm için aynı hazır kayıtla **üç tekrar** alındı. Pazar’da plan yaklaşık **3,8 sn**, canlı A kapasite uyarısı **2,4 sn**. İskele’de vinç ve feribot pencereleri ayrı ayrı yaklaşık **3,5 sn**. Sanayi’de 0/0 planında birlikte çalışma yaklaşık **3,5 sn**. Menü açılışı ve **Devam Et** ile ilk plan geçişi bu aralıkların dışında. Ortalama FPS, kare aralıklarının toplamından. Ortanca ve p95, ölçülen kare aralıklarından hesaplandı.

- **Windows** · Windows 11 yapı 26200, i7-13700H, NVIDIA RTX 3050 6 GB Laptop GPU, sürücü 617.42. x64 release EXE, 450 × 800 istemci alanı, OpenGL 3.3 Compatibility ve `--max-fps 60`. Kayıtlar izole Win32 masaüstünde. PresentMon 2.4.1’in `MsBetweenPresents` sütunu uygulamanın kare gönderimleri arasını ölçüyor. Masaüstü görüntü gösterim süresi için kullanılmadı. [PresentMon metrikleri](https://github.com/GameTechDev/PresentMon/blob/main/README-ConsoleApplication.md)
- **Android** · Pixel 8 API 36, x86_64 debug APK, 1080 × 1920 ve 60 Hz. Emülatörde `-cores 2`, 2.048 MiB RAM, `-gpu host`, OpenGL ES 3.1 Compatibility ve NVIDIA ana makine GPU’su. SurfaceFlinger’ın yalnız Son Sigorta BLAST yüzeyindeki gerçek sunum damgaları birleştirildi. Android’de ilk plan görünümünün zamanına ADB ekran örnekleme gecikmesi de dahildir. Isınmış aralıklarda ekran görüntüsü alınmadı. [Android sunum damgalarının tanımı](https://android.googlesource.com/platform/frameworks/native/+/refs/heads/main/services/surfaceflinger/FrameTracker.cpp)

0.4.0’da canlı harita hareket ederken sabit manzara ve hat çizimleri de yeniden komutlaştırılıyordu. Faz 5’te sabit minyatür ile alev, duman, vinç, pres ve hat üzerindeki hareket ayrı çiziliyor. Aynı düğme görünümleri ve kalın yazı tipi kaynağı yeniden kullanılıyor. Piksel ve uyarı metni aynı şebeke değerlerine bağlı.

### Pixel 8 emülatörü

| Aralık | Faz 4 FPS / ortanca ms / p95 ms | Faz 5 FPS / ortanca ms / p95 ms |
| --- | --- | --- |
| Pazar hat planı | 59,99 / 16,65 / 17,89 | 60,00 / 16,65 / 18,44 |
| Pazar canlı A 6/5 | 38,25 / 31,72 / 34,74 | **58,63 / 16,65 / 18,70** |
| İskele vinç | 53,50 / 16,76 / 33,04 | 59,13 / 16,67 / 18,49 |
| İskele feribot | 55,41 / 16,79 / 32,61 | 59,05 / 16,68 / 18,09 |
| Sanayi eşzamanlı çalışma | 58,19 / 16,69 / 19,00 | 59,13 / 16,67 / 18,49 |

Pazar’da A 6/5’i uyguladıktan sonraki ölçümde en uzun kare **82,43 → 68,04 ms**, 33,3 ms ve üstü kare sayısı **69 → 2**. `am start -W` açılış ortancası **0,488 → 0,478 sn**. Faz 5’te bir Sanayi denemesi **2,613 sn** sürdü. İlk planın ekran örneği ortancası **0,550 → 0,580 sn**. **Devam Et** çevresindeki en uzun ölçülen aralık **679 → 602 ms**, **Uygula ve başlat** çevresinde **64,5 → 50,2 ms**. [Faz 4 kare aralıkları](.local/phase5/evidence/android-v04-perf.json) · [Faz 5 kare aralıkları](.local/phase5/evidence/android-v05-perf.json)

### Windows release

| Aralık | Faz 4 FPS / ortanca ms / p95 ms | Faz 5 FPS / ortanca ms / p95 ms |
| --- | --- | --- |
| Pazar hat planı | 60,00 / 16,66 / 16,90 | 60,00 / 16,65 / 16,96 |
| Pazar canlı A 6/5 | 60,00 / 16,67 / 18,28 | 60,00 / 16,66 / 17,03 |
| İskele vinç | 60,01 / 16,67 / 17,83 | 60,00 / 16,66 / 17,07 |
| İskele feribot | 60,00 / 16,66 / 17,74 | 60,00 / 16,67 / 17,04 |
| Sanayi eşzamanlı çalışma | 59,99 / 16,66 / 17,59 | 60,00 / 16,65 / 17,07 |

Windows menü görünümü açılış ortancası **0,860 → 0,812 sn**. İlk plan görünümü ortancası iki sürümde **0,085 sn**. En uzun geçiş karesi **Devam Et** çevresinde **63,33 → 55,40 ms**. **Uygula ve başlat** çevresindeki en uzun aralık Sanayi’de **36,16 → 31,45 ms**. Isınmış aralıklarda 33,3 ms üstü kare yok. [Faz 4 kare aralıkları](.local/phase5/evidence/windows-v04-perf.json) · [Faz 5 kare aralıkları](.local/phase5/evidence/windows-v05-perf.json) · [İki platformun hesap çıktısı](.local/phase5/evidence/performance-summary.txt)

## Eski APK üzerine güncelleme

Android paket kimliği `com.sonsigorta.game`. İmza sertifikası aynı. İki gerçek 0.4.0 kaydı `adb install -r` ile 0.5.0 üzerine veri silmeden açıldı. İlk açılıştan önce yuvalar bayt bayt, açılıştan sonra kayıt sırası ve durum karşılaştırıldı. Şema **V3**.

| Faz 4 kaydı | Faz 5 sonucu |
| --- | --- |
| Canlı Son Feribot, sıra 152 | **5. saniye, 12 E, 410 kasa**, vinç **4/4** ve feribot seçimiyle sürdü. İngilizce, büyük metin, azaltılmış hareket ve iki kapalı ses tercihi korundu. Vardiya **980** bir kez ödedi. Kasa **1.390** oldu. İlk üçüncü devir +4 verdi. İkinci açılış toplam **9**, harcanabilir **4** gösterdi. |
| Tamamlanmış kampanya, sıra 251 | Dört final, toplam **9**, tek rozet, Sanayi **1.540 ve 18 E**, Pazar arşivinde **1.100**. Türkçe, büyük metin, azaltılmış hareket, açık efekt ve kapalı ortam tercihi korundu. İkinci açılıştaki kayıt aynı kaldı. |

[Aktif eski vardiya](.local/phase5/evidence/upgrade-v04-pier-active.png) · [Yükseltmeden sonra canlı vardiya](.local/phase5/evidence/upgrade-v05-active-5sec-12E.png) · [Bir kez ödenen feribot](.local/phase5/evidence/upgrade-v05-ferry-single-980-payment.png) · [Tamamlanmış Sanayi kaydı](.local/phase5/evidence/upgrade-v05-completed-cash-1540.png) · [Kayıt doğrulama günlüğü](.local/phase5/evidence/android-flow.jsonl)

## Teslim ve gerçek oturumlar

| Dosya | Yer |
| --- | --- |
| Oyuncu arşivi | `C:\Dev\Son_sigorta\build\playtest\SonSigorta-Faz5-Oyuncu-Testi.zip` |
| Windows EXE | `C:\Dev\Son_sigorta\build\windows\SonSigorta.exe` |
| Android APK | `C:\Dev\Son_sigorta\build\android\SonSigorta-debug.apk` |
| Doldurulan form ve gözlem notu | `C:\Dev\Son_sigorta\playtest\sonuclar` |

Arşivi çıkar ve `BASLA.txt` dosyasını aç. ZIP temiz bir klasöre çıkarıldı ve içindeki EXE ile Faz 5 referans rotası oynandı. Üç hazır görev de gözlemci başlatıcısından Windows’ta açıldı. Gözlemci akışı, çözüm ve başlangıç kayıtları oyuncu arşivinden ayrı. PDF formunun yedi alanına örnek değer girildi, kaydedilip yeniden açıldı ve sayfa görünümü incelendi. [Doldurulabilir PDF](playtest/oyuncu/Geri-Bildirim.pdf) · [Gözlemci protokolü](playtest/GOZLEMCI.md) · [Hazır kayıt görevleri](playtest/KISA_GOREVLER.md) · [Hazır kayıt açılış günlüğü](.local/phase5/evidence/observer-ready-check.log) · [Fiziksel cihaz kartı](playtest/FIZIKSEL_CIHAZ_KARTI.md)

Faz 1–4 regresyonları, temiz dört mahalle kampanyası ve Faz 5 ekonomi/yönlendirme testi geçti. [Faz 1](.local/phase5/evidence/phase1-regression.log) · [Faz 2](.local/phase5/evidence/phase2-regression.log) · [Faz 3](.local/phase5/evidence/phase3-regression.log) · [Faz 4](.local/phase5/evidence/phase4-regression.log) · [Temiz kampanya](.local/phase5/evidence/clean-campaign-ui.log)

Fiziksel telefon FPS’i, sıcaklığı, pil tüketimi, dokunma hissi ve hoparlör dengesi ölçülmedi. Fiziksel cihaz ve iOS oturumu yapılmadı. Gözlemci ilk denemede oyuncunun ne anladığını ve karşılaştığı tekrarın nedenini kaydetmek için hazır formu kullanabilir.
