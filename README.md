# Son Sigorta

**Elektriği getir, işletmeleri büyüt, mahalleyi canlandır.**

`feat/idle-rework` dalındaki V3.2, Godot 4.7.2 ile çalışır. Çınar, Pazar, İskele ve Sanayi aynı haritada 24 işletmeyi paylaşır. Windows’ta mobil ödemeler ve reklamlar kapalıdır. iOS’ta Ayarlar → Mağaza üzerinden kalıcı hakları geri yükleyebilirsin. [Destek](SUPPORT.md) · [Gizlilik](PRIVACY.md)

## Oynama

- Fırına dokunup ücretsiz elektriği bağla. Dört saniyede bir 8 para gelir. İlk yükseltmeyi ikinci ödemede alabilirsin.
- Haritayı sürükle. Fare tekerleği veya iki parmakla yakınlaştır. Sol üstteki yer adına dokununca şehrin tamamını görürsün. Alttaki yer imleri kamerayı taşır. Sağ üstteki güç göstergesi merkez panelini açar.
- Binaya dokunduğunda açılan panelde alım miktarını seç. Kısa gösterilen tutarların tamamı **i** düğmesindedir. Seviye artışı ek güç tüketmez. Merkez dolduğunda bağlı binalar çalışmayı sürdürür.
- Çınar'ın altı binasını bağla. Bir puan veya daha fazlası biriktiğinde **Prestij** ile şebekeyi devredebilirsin. **Planlar** üzerinden kalıcı gelir ve güç etkilerini alabilirsin.

- Planlar aynı listede fiyat sırasıyla açılır. Genel gelir için ilk dört kademe 12, 90, 700 ve 5.000 puandır. Sonraki fiyat her alımda iki katına çıkar.
- Bir mahallenin altı binasını 200. seviyeye ulaştır. Ortadaki temele dokunup anıtı oyun parasıyla inşa et. Bu yatırım devirden sonra kalır ve o mahallenin üretim hızını ikiye katlar.
- Hediye videolarını izlemek isteğe bağlıdır. Reklamları Kaldır alt bant ve otomatik tam ekran reklamları kapatır. Harcanmamış ücretli kredi devirde kalır.

## Ekonomi ve kayıt

[Prestij fiyatları, geri dönüş süreleri ve kayıt geçişi](IDLE_V3_1_RAPORU.md)

- Giriş sahnesi `ui/idle.tscn`, oyun verileri `data/idle.json`, TR/EN metinleri `data/strings.json` ve `data/idle_strings.json` içindedir.
- `sim/idle_money.gd` para ve puanları ondalık dizgelerle tam sayı olarak işler. `sim/idle_economy.gd` toplu teklifleri tekil fiyatların ön toplamından üretir. Son fiziksel aşama 200’dür. Gelir bonusları 50, 100, 200, 400, 600 ve sonraki her 200 seviyede devam eder.
- Devirle verilen her puan otomatik gelir çarpanına 3 ekler. Puan harcamak bu gücü azaltmaz. `sim/idle_curves.gd` içindeki `threshold` ve `points` aynı dördüncü dereceden eşik ile tam sayılı tersini kullanır. `data/idle_points.json` sadece eski V3 hakları için okunur.
- Üretim döngüsü bittiğinde kasa ve prestije uygun kazanç birlikte artar. Seviye veya plan satın alındığında eski oranla biriken tutar ve döngü evresi korunur. Oyunun kapalı olduğu sürenin en fazla sekiz saati ödenir.
- `user://idle-v3-2/` iki kayıt yuvası kullanır. Geçişte önce V3.1, yoksa V3 ve V2 kontrol edilir. Eski döneme ait süre eski oranla kapatılır. Kazanç ve o andaki puan hakkı bir kez sabitlenir. Eski bedellerle alınan planlar, harcanabilir ve bekleyen puanlar, kesirler, ayarlar ve satın alma hakları taşınır. Önceki kayıtlar değişmez.
- V2 yoksa V1 kaydı salt okunur. Eski para, seviyeler, ayarlar ve tema hakları kopyalanır. Bağlı binaları besleyecek en küçük merkez kurulur. V1 geçiş geliri prestije sayılmaz.
- Sağlam V4 kampanyası varsa Ayarlar'da tek seferlik onaylı aktarım sunulur. Dil, ses, erişilebilirlik ayarları ve tema hakları taşınır. Eski kasa, kampanya ilerlemesi, işlem geçmişi ve bekleyen siparişler V4'te korunur. Makbuzlar ile sipariş kayıtları taşınır. Yalnızca henüz teslim edilmemiş krediler ortak kasaya eklenir.

## Yerel doğrulama

Windows'ta `Windows RC2` dışa aktarma ayarına çıkış yolu olarak `build/idle-v3-2/windows/SonSigorta.exe` verilir. V3 ayrı klasörde kalır. Aşağıdaki Godot betiklerini proje kökünde `godot --path . --script res://tests/<ad>.gd` ile çalıştırabilirsin. İlk üç betik için `--headless` kullanılabilir.

| Betik | Kapsam |
| --- | --- |
| `idle_ads` | Yalıtılmış sağlayıcı ile zamanlama, tekil ödeme ve kayıt kesintileri |
| `idle_iap` | Yalıtılmış mağaza ile satın alma, geri yükleme, iade ve ortak kasa |
| `idle_v32_ui` | Plan odağı, dört anıt, TR/EN büyük metin ve mağaza görünümü |
| `idle_sim` | Döngüler, plan ve devir işlemleri, kayıt geçişi, kesintili yazma ve eski haklar |
| `idle_curves` | Tam sayı eşikleri, tek yuvarlama, kesirli döngüler ve büyük puan bakiyeleri |
| `idle_pacing` | Hızlandırılmış erken ve ileri ekonomi senaryoları |
| `idle_ui` | Normal düğmeler ve harita girişleriyle izole kayıtlı akış. Görüntü almak için `-- --screens=<mutlak-dizin>` eklenir |
| `idle_stages` | 96 bina görünümü ve ödeme hareketleri. Grafik sürücüsü ve `-- --screens=<mutlak-dizin>` gerekir |
| `idle_city_perf` | 24 aktif binalı harita. `--resolution 480x854 --disable-vsync --fixed-fps 60` ile iki kamera görünümünü karşılaştırır |

`python -B tests/idle_points.py` eski V3 eşiklerini bağımsız olarak doğrular. `--write` tabloyu yeniden üretir. `tests/idle_reference.py` eski V2 referansını korur. Sürekli gelirle hesaplanan eski satın alma süreleri V3.1 döngüleri için kabul ölçütü değildir.

## Önceki kampanya ve yayın belgeleri

Aşağıdaki bölümler `release/rc2-storekit-testflight` dalındaki kampanyaya aittir. Kampanyanın giriş sahnesi `main.tscn` korunmuştur.

Son Sigorta, bir mahallenin elektrik şebekesini yönettiğin dikey ekranlı bir 2D oyundur. Dört mahallelik kampanya Çınar’daki ilk ekmek siparişinden Sanayi Bölgesi’nde Çift Vardiya’ya uzanır. Son final Şebeke Ustası rozetini ve serbest mahalle dönüşünü açar. Oyun Godot 4.7.2 ve GDScript ile geliştirildi. Ayarlardan Türkçe veya İngilizce seçilebilir.

## 1.0.0 RC2

iPhone sürümü 1.0.0 (4) TestFlight iç testinde. [Teslim ve doğrulama sonuçları](IAP_TEST_REPORT.md)

Dört mahalleyi ve tüm finalleri ücretsiz oynayabilirsin. iPhone’da ana menüden veya duraklatma ekranından **Mağaza**’yı aç. Bakır ve Gece temalarını harita üzerinde inceleyebilirsin. İlk mahalle devrinden sonra kasa paketleri de açılır. Paketi seç, paranın gideceği mahalleyi ve yeni bakiyeyi kontrol et. Fiyatı App Store gösterir. Prestij çarpanı bu paketlere uygulanmaz.

Kalıcı temaları aynı Apple hesabıyla **Satın almaları geri yükle** üzerinden geri alabilirsin. Kullanılan kasa paketleri yeniden verilmez. Kampanya ve mahalle bakiyeleri cihazda saklanır. Windows ve Android’de mevcut temaların varsa **Hat temaları** bölümünden değiştirebilirsin.

Apple’da üç kasa paketinin ve iki temanın TR/EN metinleri, Türkiye baz fiyatları ve inceleme görselleri kayıtlı. Uygulama ve beş ürün 175 ülke ve bölge için tanımlı. [Ürün kataloğu](IAP_PRODUCT_CATALOG.md) · [Yayın kontrol listesi](IAP_RELEASE_CHECKLIST.md) · [Satın alma testleri](IAP_TEST_REPORT.md) · [iPhone kabulü](release/ios/README.md)

## 1.0.0 RC1 dağıtımı

Windows x64 ZIP’ini yeni bir klasöre çıkar ve içindeki `SonSigorta.exe`yi aç. Android release AAB’si yerel doğrulamadan geçti ve upload imzası bekliyor. Pixel 8 APK seti yerel test imzalıdır. 0.5.0’dan kayıt yükseltmesinde aynı debug sertifikasını kullanan QA APK’sı gerekir.

[Windows dağıtım ZIP’i](build/releases/1.0.0-RC1/windows/SonSigorta-1.0.0-RC1-Windows-x64.zip) · [Çıktı listesi](build/releases/1.0.0-RC1/CIKTILAR.md) · [Faz 6 raporu](FAZ6_RAPORU.md) · [iPhone derleme kılavuzu](build/releases/1.0.0-RC1/ios/IOS_DERLEME.md)

GitHub Actions üzerinden iPhone kabulü, Godot 4.7.2 ve Xcode ile elle başlatılabilir. Uygulamanın normal dokunma akışını ve App Store görüntülerini XCTest ile doğrular. [iPhone simülatör kabulü](release/ios/README.md)

## Windows’ta geliştir

Kaynak projeyi açmak için Godot 4.7.2’yi kullan.

```powershell
$godot = 'C:\Dev\Godot\Godot_v4.7.2-stable_win64_console.exe'
& $godot --headless --path 'C:\Dev\Son_sigorta' --editor --import
& $godot --path 'C:\Dev\Son_sigorta'
```

Alt sıradaki bina kartına dokunarak veya tıklayarak o binanın şalterini aç veya kes. Tek beslemeli mahallede binaya harita üzerinden de müdahale edebilirsin. İkinci hat açılınca haritadaki bina ve A/B yük düğmeleri **Hat planı**nı açar. Vardiyadan çıkmak için **Menü → Kaydet ve ana menüye dön** seçeneğini kullan. **Devam Et**, kayıtlı vardiyayı açar.

## Ses, hareket ve okuma ayarları

**Ayarlar** üzerinden Türkçe veya İngilizce, büyük metin, azaltılmış hareket, ses efektleri ve ortam/makine sesleri ayrı seçilebilir. **Gizlilik** sayfası yerel kayıtların nasıl saklandığını açıklar. Hat planı ve Vardiya Panosu’nda ayarlara girerken vardiya duraklatılmış kalır. Kısa ekranda paneli kaydırabilirsin. Onay ve vazgeçme düğmeleri panelin altında görünür kalır.

Yuvarlak **A** ve kare **B** hatları ayırır. Üçgen uyarının yanında sınır, batarya veya üretim sebebi yazılır. Küçük ekranda şalterleri ve enerjiyi aynı ekranda incelemek için kartları kaydır. Windows’ta **Tab** ile odağı değiştir, **Enter** ile seç ve **Esc** ile geri çık. Android’de sistem geri tuşu açık panelden geri döner.

Bir sonraki iş için gerekli kurulumlara kasa yetmediğinde görev kartı eksik parayı ve erişilebilir ek siparişin ödemesini gösterir. Bu siparişi doğrudan görev kartından veya Atölye’den alabilirsin.

## İlk devir ve batarya

1. Çınar’da fırın hattını aç ve 6 saniyelik ekmek siparişinden 100 para kazan. **Atölye**’de 100 paraya **Jeneratör bobini** al.
2. Apartman ve tramvay hatlarını açık tut. **Hat denemesi**ni tamamlayıp 100 paraya **Hazırlık tezgâhı** al. **Akşam sözleşmesi**nde fırını erkenden çalıştır ve kalkış için tramvay hattını açık tut. Kaçan vardiyayı **Tekrar dene** ile başlatabilirsin.
3. **Şebeke devri**ni aç, sonuçları incele ve onayla. Pazar Yeri’nde 2 harcanabilir prestijle batarya planını öğren. İlk ekmek siparişi 200 para verir. Bununla aynı atölyeden fiziksel bataryayı kur.
4. Bataryayı **Şarj** modunda 24 E’ye kadar doldur. Üç hattı da aç, **Pazarın yoğun saati**ni başlat ve bataryayı **Destek** moduna al. Kalkışta 6 jeneratör gücü ve 3 batarya gücüyle üç hattı 6 saniye boyunca besle. Sonuç ekranından mahalleye dönebilirsin.

## Belediye sözleşmesi ve İskele

1. Pazarın yoğun saati bitince bataryayı yeniden 24 E’ye doldur, **Destek** moduna al ve **Belediye sözleşmesi**ne gir. Belediye trafosu A hattına ek olarak 4 güç taşıyan B hattını açar. A hattı 5 güç taşır.
2. İlk kalkışta A’ya apartman ve fırını, B’ye tramvayı bağla. İkinci kalkış için A’ya apartman ve tramvayı, B’ye fırını bağla. Planlama boyunca saat ve batarya durur. Her pencereyi **Uygula ve başlat** ile başlat. İki pencereyi karşılayan rota 6 E ile biter.
3. İkinci devri onayla. İskele’de liman ofisinin şalterini aç ve ilk yük siparişinden **350 para** kazan. Atölyede ikinci trafo planını **3 prestije** öğren ve cihazı **300 paraya** kur. Ek gelir gerektiğinde atölyeden bir yük siparişi daha alabilirsin.
4. Soğuk depoyu A’ya, vinci B’ye bağla ve iki şalteri açık tut. **Soğuk zincir yüklemesi**nde kaldırma boyunca ikisini birlikte besle. Sonuçtan İskele’ye dönebilirsin.

Faz 1 ve Faz 2 kayıtları açıldığında kayıt sürüm 3’e yükseltilir. Önceden tamamlanan Pazar yoğun saati belediye sözleşmesini, tamamlanan soğuk zincir yüklemesi Son Feribot’u açar.

## Son Feribot, Sanayi ve serbest dönüş

1. İskele’de 200 paraya fiziksel bataryayı kur. Pazar’dan öğrendiğin planla kurabilirsin. Bataryayı 24 E’ye kadar doldur ve **Destek** moduna al.
2. **Son Feribot** tekliflerinden vinç işi veya buz ikmalini seç. Feribotla birlikte vinç **24 E**, buz ikmali **20 E** harcar. İki yan işi birden almak **32 E** gerektirir. Seçimi **Uygula ve başlat** ile devreye al.
3. Üçüncü devirle Sanayi’ye geç. Isıl fırının şalterini aç ve ilk siparişten **550 para** kazan. Atölyede **4 prestije** Vardiya Panosu planını öğren. Fiziksel pano **50**, trafo **300**, batarya **200** para tutar. Ek para gerektiğinde atölyeden parça siparişi alabilirsin.
4. **Üretim denemesi**ni panodan başlat. Ardından bataryayı şarj edip **Destek** moduna al ve **Çift Vardiya**yı aç. İki makineyi 0’da başlatmak **4 saniye ve 12 E**, ikinci makineyi 2. saniyeye almak **6 saniye ve 6 E** gerektirir. Her makine 4 saniye kesintisiz çalışmalıdır.
5. Finalden **Sanayi’de devam et** veya **Mahalle seç** eylemini kullan. Kampanya ekranına daha sonra **Menü → Kampanya** yoluyla dönebilirsin. Bir vardiya sürerken mahalle değiştirmek için vardiyanın bitmesini bekle.

## Doğrulama ve paket alma

Test ve paket alma komutları proje kökünden çalışır.

```powershell
$godot = 'C:\Dev\Godot\Godot_v4.7.2-stable_win64_console.exe'
& $godot --headless --path . --script res://tests/phase1.gd
& $godot --headless --path . --script res://tests/phase2.gd
& $godot --headless --path . --script res://tests/phase3.gd
& $godot --headless --fixed-fps 60 --path . --script res://tests/campaign_ui.gd
& $godot --headless --fixed-fps 60 --path . --script res://tests/phase4.gd
& $godot --headless --fixed-fps 60 --path . --script res://tests/phase5.gd
& $godot --headless --fixed-fps 60 --path . --script res://tests/iap.gd
python -B -m unittest discover -s tests -p test_play_verifier.py
python -B release/iap_catalog.py
$release = 'build/releases/1.0.0-RC2'
New-Item -ItemType Directory -Force -Path "$release/windows", "$release/android" | Out-Null
& $godot --headless --path . --export-release 'Windows RC2' "$release/windows/SonSigorta.exe"
& $godot --headless --path . --export-debug 'Android QA RC2' "$release/android/SonSigorta-QA.apk"
& $godot --headless --path . --export-debug 'Android Release RC2' "$release/android/debug.aab"
& $godot --headless --path . --export-release 'Android Release RC2' "$release/android/release.aab"
```

Godot 4.7.2 dışa aktarma şablonlarını kur. Android için editöre JDK 17 ve SDK yolunu göster. Release AAB, Godot’un **Install Android Build Template** komutuyla kurulan Gradle şablonunu, Android API 36, Build Tools 36.1.0 ve NDK 29.0.14206865’i kullanır. ZIP şablonunu elle açarsan editörün Android kaynaklarına içe aktarma yan dosyaları yazmaması için `android/.gdignore` dosyasını oluştur. QA APK’sını yerel debug anahtarı imzalar. [Android dışa aktarma kılavuzu](https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_android.html) · [AAB doğrulaması ve imza](build/releases/1.0.0-RC1/android/ANDROID_DOGRULAMA.md)

Simülasyon testleri geçici kayıt diziniyle çalışır. Masaüstünde izole bir profil açmak için `SON_SIGORTA_TEST_SAVE_DIR` ortam değişkenini boş bir mutlak dizine ayarla. Oyun `user://` dizinindeki iki yuvayı kullanır. RC2, V1–V3 kayıtlarını V4’e geçirir. Android 1.0.0 sürüm kodu 7, paket kimliği `com.sonsigorta.game`.

Mahalleler, işler, ekipmanlar ve fiyatlar [data/grid.json](data/grid.json) dosyasında, TR/EN metinleri [data/strings.json](data/strings.json) dosyasındadır. [Faz 5 raporu](FAZ5_RAPORU.md) · [Faz 4 raporu](FAZ4_RAPORU.md) · [Faz 3 raporu](FAZ3_RAPORU.md) · [Faz 2 teslimi](FAZ2_RAPORU.md) · [Faz 1 teslimi](FAZ1_RAPORU.md) · [Yol haritası](ROADMAP.md)

## Oyuncu testi

Oyuncu arşivini çıkar ve **BASLA.txt** dosyasını aç. Windows EXE, Android APK ve doldurulabilir form arşivde. Gözlemci protokolü, kısa görevler ve fiziksel cihaz kartı ayrı tutuluyor. Tamamlanan formlar ve gözlem notları `playtest/sonuclar` klasörüne konur. [Oyuncu arşivi](build/playtest/SonSigorta-Faz5-Oyuncu-Testi.zip) · [Gözlemci protokolü](playtest/GOZLEMCI.md) · [Hazır kayıt görevleri](playtest/KISA_GOREVLER.md) · [Sonuç klasörü](playtest/sonuclar/README.md)

## Varlıklar ve lisans

Mahalle çizimleri, simgeler ve sesler proje için üretildi. Arayüz, Godot ile gelen yazı tiplerini kullanır. Godot motoru MIT lisanslıdır. Gömülü yazı tiplerinin ve motorun diğer bileşenlerinin lisansları 4.7.2 sürümünün bildirimindedir. [Varlık kaydı](art/ASSETS.md) · [Godot lisansı](https://godotengine.org/license/) · [Godot 4.7.2 lisans bildirimleri](LICENSES/GODOT_COPYRIGHT.txt)
