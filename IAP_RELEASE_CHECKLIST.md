# Son Sigorta 1.0.0 RC2 satın alma kontrol listesi

iOS sürümü `1.0.0`, TestFlight build `4`. Android sürüm kodu `7`. Paket kimliği `com.sonsigorta.game`. Dört mahalle ve bütün finaller çevrimdışı oynanabilir. TestFlight derlemesi StoreKit ürünlerini sorgular. Windows ve Android’de yalnız kayıtlı temalar seçilebilir. [Ürün matrisi](IAP_PRODUCT_CATALOG.md) · [Test sonuçları](IAP_TEST_REPORT.md)

## App Store Connect

- [x] 22 Aralık 2026 tarihinde uygulama `6843757817` ile beş ürünün her birinde 175 ülke ve bölge doğrulandı. Üç tüketilebilir paketin Türkiye baz fiyatları sırasıyla 29,99 TL, 79,99 TL ve 199,99 TL. İki kalıcı temanın her biri 49,99 TL.
- [x] Beş ürünün kimliği, türü, Türkçe ve İngilizce metinleri katalogla eşleşiyor. Her ürünün Apple inceleme görseli `COMPLETE`. Ürünler `READY_TO_SUBMIT` durumunda. [Apple hesap kontrolü](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50922799097)
- [x] [İmzalama, doğrulama ve yükleme](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50929757090) tamamlandı. [Apple işleme ve iç test](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50931357351) durumu `VALID` ve `IN_BETA_TESTING`. 4 numarası kullanıldı.
- [ ] Fiziksel iPhone’da TestFlight ile beş fiyatı ve Sandbox işlemlerini doğrula. İptal, bekleme, ağ kesintisi, yeniden başlatma, iade ve ikinci cihazda iki temanın geri yüklenmesini ayrıca kaydet. [Apple test ortamları](https://developer.apple.com/documentation/storekit/testing-at-all-stages-of-development-with-xcode-and-the-sandbox)
- [ ] Sürüm sayfasındaki eksik alanları tamamla. [TR ve EN açıklamalar ve inceleme notları](release/ios/APP_STORE.md). Görsellerin uygunluğunu denetle ve ürünleri ilk iOS sürümüyle ilişkilendir. Fiyatlandırma, vergi, sözleşme, destek, App Privacy ve derecelendirme kararlarını hesap sahibiyle kesinleştir. App Review ve genel yayın ayrıca yetkilendirilir.

## Google Play Console

- [ ] Beş kimliği ve ürün türünü kontrol et. Her ürün için tek bir temel satın alma seçeneği, TR/EN metinleri, satış bölgeleri, fiyatlar ve vergi kategorisini Play Console’da doğrula.
- [ ] Aşağıdaki sunucu adımlarını tamamlayıp lisans test hesabıyla imzalı kapalı kanal dağıtımında fiyat, onay, iptal, bekleme, kesinti, teslimat, tekrar açma ve iade akışını doğrula.

## Teslimat ve kayıt

Bir satın alma başlatılırken oyun rastgele bir işlem niyeti oluşturur ve seçilen mahalleyi iki kayıt yuvasına yazar. Apple bu kimliği `appAccountToken`, Play ise `obfuscatedExternalProfileId` olarak işlemle geri verir. Bir kasa paketi ilk mahalle devrinden sonra alınabilir. Kaydı eşleşmeyen tüketilebilir işlem incelemeyi bekler.

V4 kaydı, V3 profilini, arşiv mahallelerini ve devam eden vardiyayı korur. İşlem defteri kendi sürümünü taşır. Anahtar, platform ve özgün işlem kimliği veya Play token’ının SHA-256 özetidir. Cüzdan ve defter aynı atomik dosya değişiminde yazılır. Diğer yuva da teslimatı kurtarabilecek duruma gelince StoreKit işlemi bitirilir veya Play tüketim/onay çağrısı yapılır. Yazma hatasında mağaza yeniden teslim edebilir.

Yeni oyun satın alınmış temaları korur ve kampanya kasalarını sıfırlar. Ödeme beklerken yeni kampanya başlarsa seçilen mahalleye henüz ulaşılamayan kredi o mahalle için saklanır. İade, bekleyen krediyi iptal eder. Harcanmış oyun parasına borç yazılmaz. Bir temanın doğrulanmış iadesi kullanım hakkını kaldırır ve seçiliyse klasik görünüme döner. Yeniden alım ayrı bir mağaza işlemi gerektirir.

Aynı mağaza hesabıyla başka bir cihazda kalıcı temalar geri yüklenebilir. Harcanabilir paketler ve kampanya kayıtları için cihazlararası eşitleme yoktur. Çevrimdışı durumda son kaydedilen sahiplik korunur. Oyuncu hesapları, platformlararası hak aktarımı ve bulut kaydı bulunmaz.

## iOS

Kaynakla birlikte sürümlenen Swift StoreKit 2 köprüsü, Godot’un `ed1daf0bf001b61586d9930840f2f1394092c079` revizyonunun başlıkları ve derleyici seçenekleriyle üretilir. Resmî `godot-storekit2` v0.2 satın alma sonucunda oyunun kalıcı yazımını beklemeden `finish()` çağırdığı için burada projenin kendi köprüsü kullanılır. [Köprü kaynağı](release/ios/storekit/StoreBridge.swift) · [Referans eklenti](https://github.com/godot-sdk-integrations/godot-storekit2/blob/v0.2/godot-storekit2/GodotStoreKit2Swift.swift)

Köprü `Transaction.updates` ve `unfinished` dinler. Yalnız doğrulanmış imza, oyun kimliği, ürün türü ve tek adet eşleşmesini teslim eder. İade için son imzalı işlem, açık geri yüklemede `AppStore.sync()` ve `currentEntitlements` okunur. Mağaza fiyatı `Product.displayPrice` alanından gelir. Cihaz için `testflight` ve aynı kodu derleyen imzasız `device-archive` modları `SON_SIGORTA_TESTFLIGHT` kullanır. Kullanıcı izni, ürün türü, pozitif fiyat ve ödeme öncesinde tekrar alınan güncel teklif kontrol edilir. Elle alınan standart simülatör çıktısında ödeme yapılmaz. Xcode’daki yerel StoreKit testi ve oyun kabulü yalıtılmış simülatörde `SON_SIGORTA_STOREKIT_TEST` ile çalışır. Yerel fiyat dosyası cihaz paketine girmez. [StoreKit Transaction](https://developer.apple.com/documentation/storekit/transaction) · [iPhone kabul komutları](release/ios/README.md)

## Android

Depodaki MIT lisanslı `GodotGooglePlayBilling` 3.3.0 eklentisinin yayın ZIP SHA-256 değeri `20d75623d6f337f08d8283c83098b73678d5f575e39247af5a8eb80588b18568`. Gradle, Play Billing 9.1.0 kullanır. Fiyat, satın alma başlatılırken kullanılacak aynı teklifin `formatted_price` alanından gelir. Bağlantı yenilendiğinde satın alımlar tekrar sorgulanır. Google’ın `PENDING` durumu hak vermez. [Eklenti sürümü](https://github.com/godot-sdk-integrations/godot-google-play-billing/releases/tag/3.3.0) · [Google sürüm takvimi](https://developer.android.com/google/play/billing/deprecation-faq)

Doğrulayıcı, sabit oyun paketi için Google Play Developer API’ye sorar. Ürünü ve işlem durumunu Google yanıtından alır. SQLite, doğrulanan token özetini ürün ve tüketilebilirlerde kurulum/niyet bağına bağlar. İade kalıcıdır. Daha önce tüketilmiş bir paket tekrar verilmez. Sunucu yalnız lisans testi kayıtlarını kabul eder. Play bağlantılı bir sunucu dağıtımı yapılmadı. [API yöntemi](https://developers.google.com/android-publisher/api-ref/rest/v3/purchases.productsv2/getproductpurchasev2) · [Google güvenli teslimat rehberi](https://developer.android.com/google/play/billing/security)

Yerel servis Python 3.10+ üzerinde çalışır. Sanal ortamda `python -m pip install -r release/play/requirements.txt` ve `python -m release.play.verify <özel-dizindeki-veritabanı-yolu>` kullan. Giriş `POST /verify`, JSON alanları `token` ve `installation`, dinleme adresi `127.0.0.1:8080`. Gerçek Google sorgusu, bu paket için yetkili Android Publisher kapsamlı Application Default Credentials gerektirir. Geçersiz istekler ve internet hataları hiçbir ödül vermez.

- [ ] Lisans testinden önce HTTPS, uygulama/istemci doğrulaması, hız sınırı ve kalıcı veritabanı ile özel bir doğrulama ortamı kurulur. Google hizmet yetkisi sunucuda tutulur. İstek gövdeleri ve token içeren Google URL’leri kayda alınmaz.
- [ ] Test derlemesinde doğrulama adresi ile izin açıkça tanımlanır. Mevcut kaynakta `VERIFY_URL` boş ve `CHECKOUT_APPROVED` kapalıdır. Doğrulanamayan yanıtta ödeme tamamlanmaz.
- [ ] Üretim öncesi Google iptal/iade bildirimleri, bağlantısız/uzun süre açılmayan cihaz, üç günlük onay süresi, destek ve kalıcı veri yedekleme prosedürü gerçek hesapla sınanır. Arka uçtaki lisans testi kısıtına ve uygulamadaki ödeme kilidine ayrı yayın onayı gerekir.
