# Son Sigorta V3.2

Kaynak dalı `feat/idle-rework`. Temiz V3.1 başlangıcı `4a558de01e223caa9dab0bcc3e928360894a7b55`. Yeni giriş sahnesi `res://ui/idle.tscn`. [PR #7](https://github.com/ilker-Akbal/Son_sigorta/pull/7) taslak olarak açıldı.

## Oyun ve ekonomi

- 24 bina planı, dört mahalle geliri, genel gelir ve merkez kapasitesi tek dikey listede. Mağaza açılışında fiyat ve sabit ikinci sıraya göre dizilir. Alım sırasında satır, odak, kamera ve seçili işletme değişmez. Tek seferlik plan yerinde Etkin olur. Tekrarlanan planlar aynı kartta bir sonraki fiyatı gösterir.
- Genel gelir kademeleri 12, 90, 700, 5.000 ve ardından iki kat artar. Kapasite 34 puan, mahalle gelirleri 43, 312, 2.318 ve 17.424 puandan başlar. Kişisel fiyatlar, 200 sonrası gelişim, devir eğrisi ve önceki yatırım hakları korundu.
- Altı bina 200 olduğunda o mahalledeki anıt temeli kalıcı açılır. Süreyi kendi mahallesinde yarıya indirir. Döngü tutarını azaltmaz. Bağlantı, yük ve prestij şartları değişmedi.

| Mahalle | Altı binanın 1→200 bedeli | Anıt | Bedel | Oran |
|---|---:|---|---:|---:|
| Çınar | 203.863.108.911 | Saat kulesi | 20.000.000.000 | %9,81 |
| Pazar | 148.616.205.957.333 | Meydan çeşmesi | 15.000.000.000.000 | %10,09 |
| İskele | 108.341.214.142.469.220 | Deniz feneri | 11.000.000.000.000.000 | %10,15 |
| Sanayi | 78.980.745.109.859.625.397 | Türbin | 8.000.000.000.000.000.000 | %10,13 |

Aday fiyatlar aynen kullanıldı. Godot 4.7.2 otomasyonunda işlem başına bir sanal saniye eklendi. Bu süreler insan oyuncu ölçümü değildir. Tek rota uzun dönem dengeyi kanıtlamaz.

| Ölçüm | Sonuç |
|---|---|
| İlk 3 puan | 583,614 sn |
| Eski V3.1 devir kaydından Çınar ve önceki gelir sınırı | 44,407 sn ve 95,373 sn |
| İlk 12 puanlık genel plan | 804,736 sn. Gelir 172 → 344/sn. Bir saniye sonra apartmanla 860/sn |
| Çınar’da altı bina 200 | 959,057 sn. Kuleye kalan üretim 8,166 sn |
| Kule | Çınar 150.672.000 → 301.344.000/sn. Şehir 2.119.263.600 → 2.269.935.600/sn |
| Hazırlanmış ileri profil, 35.000 puan ve fabrika 350 | Kalıcı planlarla 706.945.257.893.035.395.494/sn. Dört anıtla şehir ×2, bunlara iki reklam eklenince başlangıcın ×8’i |

## Kayıt ve satın alma

`idle-v3-2` iki ayrı kayıt yuvası kullanır. V3.1 ve daha eski profiller yerinde korunur. Önceki harcama fiyatları tarihsel kademe sınırında muhasebeleştirilir. Eski genel kademeler kesilmez. Birikmiş para, döngü, kesir, bekleyen ve verilmiş puanlar, makbuzlar, tema ve ayarlar taşınır. Eski kampanyanın ayarlar içindeki isteğe bağlı aktarımı yalnız teslim edilmemiş krediyi teslim eder.

Altı ürünün kimliği ve ücretli kredi miktarları [katalogda](data/iap_products.json). Fiyat gösterimi mağazanın yerel değerine bağlıdır. Temalar ve Reklamları Kaldır, doğrulanmış kalıcı hak olarak saklanır. Boş sorgu veya ağ hatası hakkı silmez. Harcama önce normal kasadan düşer. Ücretli kalan kredi devri aşar. Reklamları Kaldır otomatik reklamları devre dışı bırakır. İsteğe bağlı videolar ödül kanıtı gerektirir.

## Reklam ve veri

- Normal oyun ve menülerde aktif zaman sayılır. Gelir videosu ödemeyi, üretim videosu hızı 300 saniyeliğine iki katına çıkarır. Reklam, ödeme ve arka plan süreleri kalıcı oranla tek kez işlenir. 40/sn örneğinde iki reklam ve bir anıtla 250 ms’de 80 ödeme ve 320/sn sonuç verir.
- İlk bağlantı ve yükseltmeden sonra teklifler 120–180 aktif saniye aralığında 45 saniye görünür. Ödüller arasında 60, kasa teklifinde 600 saniye sınırı vardır. Kasa ödülü kasanın onda biriyle üç dakikalık kalıcı üretimin küçüğüdür. Ek çevrimdışı ödül önceden yazılan dönemin tutarıdır. Doğrudan hediyeler prestije sayılmaz.
- Otomatik tam ekran yalnız kalıcı kaydı yapılmış devir veya yeni anıt sonucunun kapanışında, ilk 300 saniyeden sonra, önceki otomatik reklamdan 240 ve ödülden 120 saniye geçince uygun olur.
- Sağlayıcı callback’i cihazdaki bekleyen teklifle eşleşir. Tutar, ödül ve kullanıldı işareti tek kayıtta yazılır. İkinci kopya güvenceye alınmadan yerel sağlayıcı kaydı silinmez. SSV kurulmadı. Sağlayıcı hiç bildirim iletmeden işlem sonlanırsa yalnız açılış kaydından ödül üretilmez.
- iOS [Mobile Ads 13.13.0](https://github.com/googleads/swift-package-manager-google-mobile-ads/tree/13.13.0) ve [UMP 3.1.0](https://github.com/googleads/swift-package-manager-google-user-messaging-platform/tree/3.1.0), Android Mobile Ads 25.6.0 ve UMP 4.0.0. İzin kontrolü reklam isteğinden önce yapılır. iOS’ta reklam kişiselleştirmesi ve yayıncı birinci taraf kimliği kapalıdır. ATT istenmez. İnceleme öncesi SDK beyanları ile gerçek ağ davranışı ayrıca karşılaştırılmalıdır.
- [Gizlilik](PRIVACY.md) ve [destek](SUPPORT.md) herkese açık. Reklam içerir beyanı gereklidir. [Apple veri beyanı](https://developers.google.com/admob/ios/privacy/data-disclosure) ve [Play Data Safety](https://developers.google.com/admob/android/privacy/play-data-disclosure) için IP tabanlı yaklaşık konum, cihaz kimlikleri, etkileşim ve reklam verileri, tanılama ve mağaza alımları değerlendirilmeli. Eski reklamsız kampanya belgeleri bu sürüm için geçerli değil.
- [app-ads.txt satırı](release/app-ads.txt) hazır. [Geliştirici alan adının kökünde](https://support.google.com/admob/answer/9363762?hl=en) yayımlandığı doğrulanmadı. AdMob mağaza bağlantısı, inceleme, ödeme hesabı kimlik doğrulaması ve uygulamaya özel UMP mesajları açık. Yaş beyanı, hedef kitle ve takip kararları kullanıcı adına doldurulmadı.

## Hedefli kanıtlar

Godot `4.7.2.stable.official.ed1daf0bf` ile izole profiller kullanıldı. Tüm tarihsel kampanya, 96 görünüm ve eski Android güncelleme rotaları çalıştırılmadı.

| Kontrol | Gerçek kapsam |
|---|---|
| idle_curves, idle_sim, idle_pacing | Geçti. İki V3.1 profili, eski kademeler, anıt, 199→200, devir, 250 ms, birleşik zaman adımı, gecikmiş ödeme, kayıt kesintisi ve üretim |
| idle_ui, idle_v32_ui | Geçti. Giriş olaylarıyla yükseltme, yeniden açılış, +3 devir, plan satın alma, 23→11 ve 12→90, dört anıt, TR/EN büyük metin. 450×800 otomasyonunda satın alma öncesi ve sonrası kaydırma 230, düğme dikdörtgeni aynı |
| idle_ads | Yalıtılmış bağdaştırıcıyla dört ödül, doluluk, iptal, geç ve tekrarlı bildirim, başarısız yazım, çevrimdışı dönem, otomatik reklam ve iade sonrası banner ölçüsü geçti |
| idle_iap | Yerel taklit mağazada 42/42. 250 kredinin 10’u harcandı, devir ve yeniden açılışta 240 kaldı. İptal, bekleyen işlem, iade, hak geri yükleme ve tek acknowledge dahil |
| Windows | `build/idle-v3-2/windows/SonSigorta.exe`. İki bağımsız headless süreçte hazır kayıt seviyesi 100 korundu. Kasa 31.819.191 → 32.396.431 → 42.213.755. Fare olayları kaynak üzerinden otomatik üretildi. İnsan tarafından EXE üzerinde fiziksel tıklama doğrulanmadı. V3.1 EXE özeti değişmedi |
| Android | `build/idle-v3-2/android/SonSigorta-QA.apk` v2 imza kontrolü geçti. API 36 emülatöründe 1080×1920, 168 px alt bant ve 84 px hareket alanı, TR/EN büyük metin, alt düğme, teklif, L2 yeniden açılış ve resmi Google test videosuyla +64 ek ödeme. Ayrı yerel SDK kontrolünde interstitial. Son iade ölçüsü düzeltmesinden önceki ekran kanıtı kullanıldı. Play Console kullanıcı isteğiyle kapsam dışı, canlı doğrulayıcı bağlı değil ve ödeme kapalı |

Windows ve Android son paket kaynağı `3d3b230`. Test görselleri ile mağazaya uygun reklamsız simülatör görselleri ayrı tutulur.

## Apple

- [Canlı durum](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/52170886822) ilk sorguda sürüm 1.0.0 için 2, 3, 4 kayıtlı. Build 4 eski oyundur. Dağıtım kimliği ve Son Sigorta App Store RC2 profili 21 Aralık 2027’ye kadar geçerli. Reklamları Kaldır için 175 bölge ve Türkiye baz fiyatı ₺99,99 doğrulandı.
- [Metin karşılaştırması](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/52171699419) ve [TR/EN taslak güncellemesi](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/52171766872) geçti. App Store 1.0 taslağına açıklamalar, anahtar kelimeler, alt başlıklar ve doğrulanmış bağlantılar eklendi. Mevcut alanların üzerine yazılmadı.

- [StoreKitTest](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/52170891152/job/161325506115) iPhone 17 Pro, iOS 26.2 ve Xcode 26.2 (17C52) üzerinde `655f4a5` için başarılı. Altı yerel fiyat, altı doğrulanmış satın alma ve teslimat onayından sonraki finish, üç kalıcı ürünün geri yüklenmesi, Reklamları Kaldır iadesi, iptali ve bekleyen işlemi geçti. Sonraki değişiklikler StoreKit köprüsünü veya katalog verisini değiştirmedi. Bu test gerçek Sandbox hesabı kullanmadı.
- Aynı koşuda iPhone 17 Pro’da Türkçe fırını bağlama ve tekrar açma geçti. 1206×2622 RGB görüntüde +184 çevrimdışı para ve iki seçenek görüldü. Test reklamının callback’i geldi ancak XCTest süreci reklam açıkken sonlandırdı. Kapanış anındaki ödül sayısı 0 olduğundan genel kabul başarısız oldu. [İkinci koşuda](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/52172036991) paket derlendi ve simülatör ilk açılışta 300 saniyeyi aştı. Yeni akış aynı profili görsel çekimi için değiştirmeden önce bekleyen işlemi yeniden açıp kontrol eder.
- [Build 5](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/52174444199) kaynağı `79620aea3034f1a8026adcfb9bd44ee6823d5842`. `3d3b230` sonrasında yalnız iOS test akışı değişti. Apple Distribution imzası, profil, uygulama kimliği, arm64 arşivi, idle giriş sahnesi ve resmi Google test reklamı kanalı doğrulandı. Apple altool 90725 uyarısı iOS 26.5 SDK ile ilgili. Yükleme kabul edildi. Uyarıda Nisan 2027 için iOS 27 SDK gereksinimi belirtiliyor.
- [Yalnız hesap sahibine erişim](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/52175859142) verildi. [Apple sorgusu](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/52175926885) `COMPLETE`, `VALID`, `IN_BETA_TESTING` döndürdü. Son sorguda kategori, FOUR_PLUS yaş derecesi ve inceleme iletişim alanları da doluydu. Yaş derecesinden çocuklara yönelik ürün kararı çıkarılmadı.
- **Fiziksel iPhone / TestFlight 1.0.0 (5)**. Hesap sahibi Mağaza’da ürünün göründüğünü, Reklamları Kaldır için Sandbox satın alımı ile geri yüklemenin başarılı olduğunu ve banner’ın kalktığını bildirdi. Bu kullanıcı geri bildirimidir. Otomatik tam ekran reklamın telefon üzerinde engellendiği, iade ve iptal akışları veya gerçek ücretli işlem bu bildirimden çıkarılmadı.
- İlk sorgudan sonra App Store Connect üzerindeki üç kredi paketi ve Reklamları Kaldır için yerelleştirmeler değişti. Bunların üzerine yazılmadı. Baz fiyatlar değişmedi. TestFlight resmi test reklamları kullanır. Dağıtım reklamlı App Store paketi ayrı `archive` kanalı gerektirir.

## iPhone görselleri ve reklam teslimi

- [iPhone 17 Pro Max](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/52174326808) macOS 26.7.3 x86_64, Xcode 26.2 (17C52), iOS 26.2, Godot 4.7.2 ve aynı `79620ae` kaynağıyla çalıştı. Fırın normal dokunuşla açıldı. Yeniden girişte +192 ve isteğe bağlı +192 göründü. Resmi test videosu `reward offline` gönderdi. Uygulama reklam açıkken sonlandı. Aynı kayıtla tekrar başlatılınca `acknowledged` görüldü ve gerçek kayıtta `reward_claims` 0 → 1 oldu. Kasa 472 → 888 değişimine normal üretim de dahil. Ödül tutarı olarak bu fark kullanılmadı.
- Bu koşuda ilk istekte doluluk sorunu, sonraki açılışlarda banner ve dört ödül türünün hazır olduğu kaydedildi. `UMP error 4` ardından SDK `canRequestAds=1` döndürdü. Canlı izin formu, reklam sunumu ve otomatik tam ekran gösterimi bu testle doğrulanmadı.
- Koşunun Türkçe önizlemesi geçti. İngilizce Ayarlar kontrolü haritada kaldığı için genel sonuç başarısız. Görsel incelemede arkadaki Locate düğmesinin açık kazanç penceresinden de okunduğu görüldü. Bu kare mağazaya alınmadı. Çekim kontrolü görünür pencereyi ve yeni kareyi bekleyecek şekilde değiştirildi.
- [Soğuk açılışta](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/52180647318) 75 saniyelik sınırda hâlâ Godot logosu görüldü. Yalnız simülatör açılışı için azami bekleme 300 saniyeye çıkarıldı. [Başarılı Pro Max çekimi](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/52347924125) `7ed60a7d27d0ff449b98980b98d1150fed8e4ff0` üzerinde aynı araç sürümleriyle ilk bağlantı, TR ve EN önizlemelerini geçti. Build 5’ten sonra oyunun kendisi, katalog, iOS köprüleri ve paketleme betiği değişmedi. Bu koşuda ödül ve satın alma tekrarlanmadı.
- TR normal boy ve EN büyük metinde harita, saat kulesi, liste, sağ teklif, alt banner, yükseltme paneli, mağaza ve geri yükleme düğmesi gözle incelendi. İki çevrimdışı seçeneği Türkçe karede görünür. İngilizce karede o an yalnız Continue vardı. Liste kaydırılabilir, son görünen satır kısmen görünür. Esas düğmeler güvenli alanda. İlk bağlantıdan sonraki ileri şehir her dilde yalnız simülatör uygulama verisine konan hazır kayıttır. Listeleme çekiminde reklam isteği devre dışıdır. Mağaza çekimleri Türkiye fiyatlarıyla yerel StoreKit test kataloğunu kullanır. Fiziksel telefon geri bildirimi ayrıdır.
- Yerel arşiv `build/idle-v3-2/SonSigorta-V3.2-gorseller.zip` içinde 35 PNG ve boyutlarla SHA-256 değerlerini içeren `manifest.json` var. 10 Godot, 7 Android, 12 iPhone kabul karesi, 4 mağaza ve 2 ürün karesi. 17 Pro 1206×2622, 17 Pro Max 1320×2868. On sekiz iPhone görüntüsü dikey ve opak RGB. ZIP bütünlüğü ile dosya özetleri doğrulandı. Arşivin SHA-256 değeri `c53588362a5bb28bb62369fe4f67376fe21f8715f8922d22b626624a1f79e3a4`.

## App Store Connect durumu · 28 Aralık 2026

- [Reklamları Kaldır](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/52356640595) ürününe incelenmiş Türkçe mağaza karesi eklendi. Görsel COMPLETE, ürün READY_TO_SUBMIT. Mevcut notta geri yükleme talimatı bulundu ve korundu. [Apple sorgusunda](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/52357471023) altı ürün bu durumda. Bölge sayısı ilk okumadaki 175’ten uygulama ve altı ürün için 146’ya değişmiş. Bu çalışmada ülke, fiyat ve ürün miktarları değiştirilmedi.
- [İlk yazım](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/52356775100) Türkçe kareleri ekledi. Yerleşim durumu ACTIVE döndüğünden doğrulama durdu. Taslak sürüm ve görsel durumu ayrı doğrulandı. [Kimlik kontrolü](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/52357231318) TR 2/2 ve EN 0/2 buldu. [Tamamlama işleminde](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/52357333829) yalnız eksik İngilizce kareler yerleştirildi. İki dilde de sırasıyla Çınar ve Kalıcı planlar doğrulandı. Yinelenen görsel, yabancı kayıt, gecikmeli işlem ve inceleme notu koruması ayrıca yerel API taklidinde sınandı.
- Bu dalın iç testi 1.0.0 (5) IN_BETA_TESTING. Eş zamanlı ayrı `release/idle-store-146` dalından [üretim reklamlı build 6](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/52349363329) yüklenmiş. Kaynağı `ac46fd61fc7a924a5b680ec5cd2cbcccb44d3a67`. [Salt okunur son kontrol](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/52357790534) build 6 için COMPLETE, VALID ve READY_FOR_BETA_TESTING döndürdü. App Store 1.0 taslağında seçili build 6, durum PREPARE_FOR_SUBMISSION. Bu çalışmada o dal, seçili build ve testçi erişimi değiştirilmedi. Build 5 üzerindeki Sandbox ve test reklamı sonuçları build 6 için tekrarlanmış sayılmaz.
- **İncelemeye gönderilmedi, onaylanmadı, yayında değil.** Altı ürünün başvuruya dahil edilmesi, üretim adayındaki UMP ve ATT kararları, App Privacy ve reklam beyanları, AdMob eşleştirmesi, app-ads.txt yayını ve hesap doğrulaması bu çalışmada kesinleştirilmedi. Üretim reklamlarıyla otomatik izleme veya tıklama yapılmadı. Play Console kapsam dışı tutuldu.
