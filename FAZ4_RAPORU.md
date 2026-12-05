# Son Sigorta · Faz 4 teslimi

Godot 4.7.2, GDScript · Android 0.4.0 (kod 4)

## Faz 3 ekranlarından çıkan değişiklikler

Çınar’da fırın, kart ve ilerleme takibi çalışıyordu. Eski ilk sipariş görüntüsünde harita büyük bir alan kaplıyor, pencere ışıkları ve fırın küçük kalıyordu. Çınar ağacı ile kemerli fırın artık silüeti ayırıyor. Şalter kartları kapalı, açık ama talep yok ve besleniyor durumlarını üç ayrı işaret ve metinle gösteriyor. [Önceki Çınar ekranı](.local/evidence/04-cinar-start.png)

Pazar’ın önceki hat planında 6/5 uyarısı ve güç tahmini görünüyordu. Fırın satırındaki genel güç uyarısı hat kapasitesiyle boş bataryayı ayırmıyordu. Şimdi kurulu düzen, taslak ve beslenemeyen binanın sebebi ayrı görünüyor. Feribot tekliflerinin ayrı rezerv bilgilerine seçilen işlerin ortak bütçesi eklendi. Sanayi çizelgesinde iki makinenin kesişimi sayı, açık kenar ve zaman aralığıyla işaretlendi. Onay ve iptal, kaydırılabilir karar içeriğinin altında sabit. [Önceki Pazar planı](.local/phase4/evidence/baseline-market-v3-window-two-overload.png) · [Önceki feribot bütçesi](.local/phase4/evidence/baseline-ferry-v3-ice-selected.png) · [Önceki Vardiya Panosu](.local/phase3/evidence/industry-16-double-shift-0-2-tr-16x9.png)

## Dört mahalle ve karar ekranları

| Mahalle | Canlı durum ve ekran görüntüsü |
| --- | --- |
| Çınar Mahallesi | Çınar ağacı, apartman pencereleri ve kemerli fırın. İlk şalter açıldığında fırının ışığı ve ilerleme birlikte görüldü. Ödeme satırı ilk ekmek siparişinden **100 para** geldiğini gösterdi. [Şalter kapalı](.local/phase4/evidence/cinar-01-tall-first-order-switch-off-tr.png) · [Fırın çalışıyor](.local/phase4/evidence/cinar-02-tall-oven-powered-and-progress-tr.png) · [Türkçe ödeme](.local/phase4/evidence/cinar-03-tall-bread-payment-tr.png) · [İngilizce ödeme](.local/phase4/evidence/cinar-04-tall-first-payment-en.png) |
| Pazar Yeri | Çizgili tenteler, tramvay durağı, yuvarlak A ve kare B. Fırındaki kapasite kaybı hat özeti ve haritada aynı üçgenle işaretlenir. [Pazar durum ekranı](.local/phase4/evidence/market-04-overload-large-tr-gray.png) |
| İskele | Vinç kolu, halat babaları ve feribot rampası. Teklifteki vinç, buz ve feribot işaretleri sahnedeki işi gösterir. [Canlı feribot rampası](.local/phase4/evidence/pier-07-live-ferry-ramp-reduced-motion.png) |
| Sanayi Bölgesi | Yüksek bacalı ısıl fırın ve açık gövdeli pres. İlerleme kartı bekleyen, çalışan, gücü kesilen ve bitiren makineyi yazar. [Fırın çalışıyor ve pres bekliyor](.local/phase4/evidence/industry-21-live-oven-working-press-waiting.png) · [Ortak besleme](.local/phase4/evidence/industry-22-live-shared-shift-power.png) |

Kampanya ekranı aynı mahalle işaretlerini, dört final adını ve Şebeke Ustası rozetini gösterir. Seçili mahalle çerçeve ve **Buradasın** etiketiyle ayırt edilir. [Kampanya Türkçe](.local/phase4/evidence/campaign-01-four-districts-default-tr.png) · [Kampanya İngilizce büyük metin](.local/phase4/evidence/campaign-02-four-districts-large-en.png)

## Android kabul akışları

**A · Pazar’ın ikinci penceresi.** Faz 3 paketinde ilk pencere doğru dağıtımla bitti. İkinci pencerenin başında kayıt **3. saniye, 15 E, 300 kasa** idi. Faz 4’te efektler ve ortam sesi kapalıyken **A 6/5**, **Fırın beslenemiyor · A hattı sınırı** ve **5/9 güç** görüldü. Fırın B’ye ve tramvay A’ya alınca taslak **A 5/5, B 4/4** ve **9/9 güç** gösterdi. Tek onayla sözleşme tamamlandı. Ölçüm **18 E tüketim, 6 E rezerv, +360 para ve 660 kasa** oldu. Android’de gri ton ayarı da açıldı. ADB ham kareyi renkli verdiği için rapordaki gri örnek aynı kareden üretildi. [Faz 3 önce](.local/phase4/evidence/baseline-market-v3-window-two-overload.png) · [Faz 4 neden ve harita](.local/phase4/evidence/market-04-overload-large-tr-gray.png) · [Gri tonlu plan](.local/phase4/evidence/market-09-shipping-plan-large-tr-monochrome.png) · [Düzeltilen İngilizce taslak](.local/phase4/evidence/market-11-shipping-fixed-draft-large-en.png) · [Ödenmiş sonuç](.local/phase4/evidence/market-12-shipping-paid-large-en.png)

**B · Azaltılmış hareket.** İskele’de iki iş seçildiğinde tahmin **32 E** ve feribot için açık **8 E** göründü. Vinç ve feribot toplam **24 E** kullanır. Dokunarak seçilen buz ve feribot **12 saniyede 20 E** tüketti, **4 E** kaldı ve **875 para** ödendi. [İki işin açığı](.local/phase4/evidence/pier-05-both-offers-shortfall-large-tr.png) · [İngilizce buz teklifi](.local/phase4/evidence/pier-06-ice-selected-large-en-short.png) · [Android sonucu](.local/phase4/evidence/pier-08-ferry-success-4E-large-en.png)

Aynı kampanyada devirle Sanayi’ye geçildi. İlk sipariş 550 ödedi ve pano planı 4 prestijle öğrenildi. Pano, trafo ve batarya yerel parayla kuruldu. Azaltılmış hareket ve büyük metin açıkken **0/2** finali **6 saniye, 6 E tüketim, 18 E rezerv ve 1.100 ödeme** ile bitti. 0/0 ve 0/2 planlarının ikisinde de tepe talep 9 güçtü. 0/0 önizlemesi **4 saniye ve 12 E** gösterdi. 0/4 önizlemesi **8 saniyenin 6 saniyelik sınırı aştığını** gösterdi. [Dört prestij onayı Türkçe](.local/phase4/evidence/industry-07-buy-4-prestige-tr.png) · [Dört prestij onayı İngilizce](.local/phase4/evidence/industry-05-buy-4-prestige-en.png) · [0/0 tahmini](.local/phase4/evidence/industry-15-0-0-board-large-tr.png) · [0/4 süre uyarısı](.local/phase4/evidence/industry-16-0-4-deadline-large-tr.png) · [0/2 Android sonucu](.local/phase4/evidence/industry-23-final-campaign-6s-6E-large-en.png)

**C · Arka plan ve gerçek ses.** Pazar’daki ek ekmek siparişi **2. saniyede** Android ana ekranına alındı. Arka planda kayıt sırası ve süre aynı kaldı. Uygulama öne alındığında işlem 3. saniyeden sürdü. Efekt ve ortam tercihleri korundu. Android medya çıkışından alınan kayıtta fırın çalışırken düşük seviyeli ortam ve makine sesi, tamamlanınca bir ödeme melodisi duyuldu. Tekrar açılan makbuzda ikinci melodi görülmedi. Kasa **1.100 → 1.650** oldu ve tekrar açılışta aynı kayıt sırası kaldı. [Gerçek görüntü ve ses kaydı](.local/phase4/evidence/android-market-resume-and-receipt.mp4) · [Dalga biçimi karşılaştırması](.local/phase4/evidence/android-audio-analysis.txt) · [Tekrar açılan makbuz](.local/phase4/evidence/sound-04-reopened-receipt-1650.png) · [Kayıt aracı](https://github.com/Genymobile/scrcpy/releases/tag/v3.3.4)

Ses uygulamasında mahalle ortamı, ısıtma ve hareketli ekipman için birer oynatıcı var. Arka planda akışlar duraklatılır ve aynı oynatıcılar devam eder. Kapasite uyarısı kesintinin başlangıcında tetiklenir. Ödeme sesi, yeni ödemenin kayıt yazımı başarıyla bitince çalar. [Varlık kaydı](art/ASSETS.md) · [Olay testi](.local/phase4/evidence/phase4-ui-and-events.log)

## Küçük ekran ölçümleri ve geri tuşu

Pixel 8’de **1080 × 2400** ve **1080 × 1920** dikey boyutlar kullanıldı. Android `wm density` değeri **420 dpi** idi. Ekrandan ölçülen pikseller **420/160 = 2,625** değerine bölündü. Ölçümler görünür dış sınırlar üzerinden alındı. [Android dokunma alanı kılavuzu](https://developer.android.com/guide/topics/ui/accessibility/apps#use-large-simple-controls) · [Ölçüm çıktısı](.local/phase4/evidence/shipping-touch-measurements.txt)

| Dokunma alanı | Görüntüde px | Hesaplanan dp |
| --- | --- | --- |
| A seçimi | 130 × 175 | 49,5 × 66,7 |
| B seçimi | 130 × 174 | 49,5 × 66,3 |
| Uygula ve başlat | 541 × 130 | 206,1 × 49,5 |
| Vazgeç | 370 × 130 | 141,0 × 49,5 |
| İlk fırın şalteri | 326 × 174 | 124,2 × 66,3 |

| Gerçek ekran renkleri | Metin / zemin | Kontrast |
| --- | --- | --- |
| Pazar 6/5 ve fırın sebebi | `#FFC3A1` / `#223A31` | **7,90:1** |
| Feribot enerji açığı | `#FFC3A1` / `#223A31` | **7,90:1** |
| Feribot enerji tahmini | `#F7BD65` / `#223A31` | **7,23:1** |

Kontrast için son ekran görüntülerinde metin ve zemin pikselleri örneklendi. Yukarıdaki üç eşleşme 4,5:1 hedefini geçti. [WCAG kontrast yöntemi](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html) · [Piksel örneği çıktısı](.local/phase4/evidence/screen-measurements.txt)

Büyük metin nominal font boyutlarını yaklaşık %23 büyütür. Kaydırma sırasında ana eylem düğmeleri sabit kaldı. Pazar planında Android geri tuşu ayarlardan aynı plana döndü. Vardiya Panosu satın alma önizlemesinde geri tuşu Atölye’ye döndü ve **550 kasa, 4 harcanabilir prestij** korundu. [Türkçe kısa ekran](.local/phase4/evidence/market-09-shipping-system-back-plan-large-tr.png) · [İngilizce kısa ekran](.local/phase4/evidence/market-10-shipping-system-back-plan-large-en.png) · [Kaydırma sonrası pil düğmeleri](.local/phase4/evidence/industry-19-large-game-after-swipe-en.png) · [Satın almadan geri dönüş](.local/phase4/evidence/industry-06-system-back-cancelled-purchase-unchanged.png)

## Kayıt ve paketler

Faz 3 APK’sı yeni paket alınmadan önce arşivlendi. Android paket kimliği `com.sonsigorta.game` ve debug imzası aynı. `adb install -r` ile ilk başlatmadan önce iki kayıt yuvası da bayt bayt karşılaştırıldı. Kayıt biçimi **V3** kaldı. Yeni ayarlar eski profilde büyük metin kapalı, efekt ve ortam açık varsayımlarını kullanır. Dil ve mevcut hareket tercihi korunur. [Faz 3 APK arşivi](.local/phase4/legacy/SonSigorta-Faz3-0.3.0.apk)

| Faz 3 kaydı | Faz 4’te doğrulanan |
| --- | --- |
| Pazar ikinci kalkış planı, kayıt sırası 97 | 3. saniye, 15 E, 300 kasa ve Tramvay B ayarı korundu. Planlamada ayar değişimi süreyi başlatmadı. |
| İskele teklif planı, kayıt sırası 139 | Buz seçimi, 0. saniye, 24 E ve 410 kasa korundu. [Açılan teklifler](.local/phase4/evidence/pier-01-shipping-upgrade-ice-plan.png) |
| Tamamlanmış kampanya, kayıt sırası 246 | Dört final, 9 prestij, bir rozet, Pazar’da 1.100 ve Sanayi’de 1.540 kasa, 18 E korundu. [Sanayi kaydı](.local/phase4/evidence/shipping-completed-industry-short.png) |

| Paket | Yol |
| --- | --- |
| Windows x64 | `C:\Dev\Son_sigorta\build\windows\SonSigorta.exe` |
| Android debug · arm64 ve x86_64 | `C:\Dev\Son_sigorta\build\android\SonSigorta-debug.apk` |

İzole Windows masaüstünde fareyle fırın B’ye ve tramvay A’ya alındı. Klavyeyle Ayarlar açıldı ve büyük metin seçildi. Devir önizlemesinde **Esc** ile dönüldü. Tekrar açılan önizlemede **Tab** ile **Devri onayla** seçilip **Enter** ile devir yapıldı. [Klavye odağı](.local/phase4/evidence/windows-03-keyboard-large-text-focus.png) · [Fareyle hat taslağı](.local/phase4/evidence/windows-06-route-mouse-draft.png) · [Onay düğmesi odağı](.local/phase4/evidence/windows-10-transfer-confirm-focused.png)

Faz 1–3 regresyonları, temiz profilden dört mahalle kampanyası ve Faz 4 olay/yerleşim testi çalıştı. [Faz 1](.local/phase4/evidence/phase1-regression.log) · [Faz 2](.local/phase4/evidence/phase2-regression.log) · [Faz 3](.local/phase4/evidence/phase3-regression.log) · [Temiz profil](.local/phase4/evidence/campaign-ui-final.log)

Donanım kapsamı izole Windows masaüstü ve Pixel 8 API 36 x86_64 emülatörüydü. Fiziksel telefonun dokunma hissi, hoparlör dengesi, iOS ve ilk kez oynayan bir kişinin kararları bu fazda ölçülmedi.
