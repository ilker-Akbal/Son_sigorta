# Son Sigorta 1.0.0 RC2 satın alma kontrol listesi

RC2 kaynak sürümünde iOS build numarası 2, Android sürüm kodu 7, paket kimliği `com.sonsigorta.game`. Ücretli ödeme iki platformda da kapalıdır. Dört mahalle ve bütün finaller çevrimdışı oynanabilir. Mağaza ana menüden ve duraklatma menüsünden açılır. [Ürün matrisi](IAP_PRODUCT_CATALOG.md) · [Test sonuçları](IAP_TEST_REPORT.md)

## Mağaza hesaplarında bekleyen işler

- [ ] Hesap sahibi beş ürünün her biri için Türkiye ve diğer bölgelerdeki fiyatı, satış bölgelerini ve vergi kategorisini onaylar. Katalogdaki her satır ayrı karardır.
- [ ] App Store Connect uygulama `6843757817` ve Play Console uygulama `com.sonsigorta.game` için matristeki kimlik ve türleri birebir girer. Üç kasa paketini tüketilebilir, iki temayı kalıcı tanımlar. Play’de tek adetlik, tek temel satın alma seçeneği kullanır.
- [ ] TR ve EN mağaza metinlerini ve her ürünün IAP inceleme görselini tamamlar. GitHub kabul görüntüleri oyun testi kanıtıdır. IAP inceleme görselleri bekliyor. [Apple ürün oluşturma](https://developer.apple.com/help/app-store-connect/manage-in-app-purchases/create-consumable-or-non-consumable-in-app-purchases)
- [ ] Apple Sandbox/TestFlight ve Google Play kapalı test kanalında platformdan gelen fiyatları, onay, iptal, bekleme, kesinti, tekrar açma, iade ve ikinci cihazda tema geri yüklemeyi doğrular. Google lisans testini gerçek dağıtım imzalı test paketiyle yapar.
- [ ] Mağaza sözleşmeleri, gizlilik beyanları, destek/iade yöntemi ve numaraların yüklemeye uygunluğu hesap sahibi tarafından doğrulanır. Sonrasında ödeme açma ve mağaza incelemesine gönderme için ayrı yayın kararı gerekir.

## Teslimat ve kayıt

Bir satın alma başlatılırken oyun rastgele bir işlem niyeti oluşturur ve seçilen mahalleyi iki kayıt yuvasına yazar. Apple bu kimliği `appAccountToken`, Play ise `obfuscatedExternalProfileId` olarak işlemle geri verir. Bir kasa paketi ilk mahalle devrinden sonra alınabilir. Kaydı eşleşmeyen tüketilebilir işlem incelemeyi bekler.

V4 kaydı, V3 profilini, arşiv mahallelerini ve devam eden vardiyayı korur. İşlem defteri kendi sürümünü taşır. Anahtar, platform ve özgün işlem kimliği veya Play token’ının SHA-256 özetidir. Cüzdan ve defter aynı atomik dosya değişiminde yazılır. Diğer yuva da teslimatı kurtarabilecek duruma gelince StoreKit işlemi bitirilir veya Play tüketim/onay çağrısı yapılır. Yazma hatasında mağaza yeniden teslim edebilir.

Yeni oyun satın alınmış temaları korur ve kampanya kasalarını sıfırlar. Ödeme beklerken yeni kampanya başlarsa seçilen mahalleye henüz ulaşılamayan kredi o mahalle için saklanır. İade, bekleyen krediyi iptal eder. Harcanmış oyun parasına borç yazılmaz. Bir temanın doğrulanmış iadesi kullanım hakkını kaldırır ve seçiliyse klasik görünüme döner. Yeniden alım ayrı bir mağaza işlemi gerektirir.

Aynı mağaza hesabıyla başka bir cihazda kalıcı temalar geri yüklenebilir. Harcanabilir paketler ve kampanya kayıtları için cihazlararası eşitleme yoktur. Çevrimdışı durumda son kaydedilen sahiplik korunur. Oyuncu hesapları, platformlararası hak aktarımı ve bulut kaydı bulunmaz.

## iOS

Kaynakla birlikte sürümlenen Swift StoreKit 2 köprüsü, Godot’un `ed1daf0bf001b61586d9930840f2f1394092c079` revizyonunun başlıkları ve derleyici seçenekleriyle üretilir. Resmî `godot-storekit2` v0.2 satın alma sonucunda oyunun kalıcı yazımını beklemeden `finish()` çağırdığı için burada projenin kendi köprüsü kullanılır. [Köprü kaynağı](release/ios/storekit/StoreBridge.swift) · [Referans eklenti](https://github.com/godot-sdk-integrations/godot-storekit2/blob/v0.2/godot-storekit2/GodotStoreKit2Swift.swift)

Köprü `Transaction.updates` ve `unfinished` dinler. Yalnız doğrulanmış imza, oyun kimliği, ürün türü ve tek adet eşleşmesini teslim eder. İade için son imzalı işlem, açık geri yüklemede `AppStore.sync()` ve `currentEntitlements` okunur. Mağaza fiyatı `Product.displayPrice` alanından gelir. Oyunun Release simülatör ve cihaz derlemelerinde ödeme kilidi sabittir. Yerel StoreKit testi ayrı XCTest hedefinde ve yalıtılmış simülatörde çalışır. [StoreKit Transaction](https://developer.apple.com/documentation/storekit/transaction) · [iPhone kabul komutları](release/ios/README.md)

## Android

Depodaki MIT lisanslı `GodotGooglePlayBilling` 3.3.0 eklentisinin yayın ZIP SHA-256 değeri `20d75623d6f337f08d8283c83098b73678d5f575e39247af5a8eb80588b18568`. Gradle, Play Billing 9.1.0 kullanır. Fiyat, satın alma başlatılırken kullanılacak aynı teklifin `formatted_price` alanından gelir. Bağlantı yenilendiğinde satın alımlar tekrar sorgulanır. Google’ın `PENDING` durumu hak vermez. [Eklenti sürümü](https://github.com/godot-sdk-integrations/godot-google-play-billing/releases/tag/3.3.0) · [Google sürüm takvimi](https://developer.android.com/google/play/billing/deprecation-faq)

Doğrulayıcı, sabit oyun paketi için Google Play Developer API’ye sorar. Ürünü ve işlem durumunu Google yanıtından alır. SQLite, doğrulanan token özetini ürün ve tüketilebilirlerde kurulum/niyet bağına bağlar. İade kalıcıdır. Daha önce tüketilmiş bir paket tekrar verilmez. Sunucu yalnız lisans testi kayıtlarını kabul eder. Play bağlantılı bir sunucu dağıtımı yapılmadı. [API yöntemi](https://developers.google.com/android-publisher/api-ref/rest/v3/purchases.productsv2/getproductpurchasev2) · [Google güvenli teslimat rehberi](https://developer.android.com/google/play/billing/security)

Yerel servis Python 3.10+ üzerinde çalışır. Sanal ortamda `python -m pip install -r release/play/requirements.txt` ve `python -m release.play.verify <özel-dizindeki-veritabanı-yolu>` kullan. Giriş `POST /verify`, JSON alanları `token` ve `installation`, dinleme adresi `127.0.0.1:8080`. Gerçek Google sorgusu, bu paket için yetkili Android Publisher kapsamlı Application Default Credentials gerektirir. Geçersiz istekler ve internet hataları hiçbir ödül vermez.

- [ ] Lisans testinden önce HTTPS, uygulama/istemci doğrulaması, hız sınırı ve kalıcı veritabanı ile özel bir doğrulama ortamı kurulur. Google hizmet yetkisi sunucuda tutulur. İstek gövdeleri ve token içeren Google URL’leri kayda alınmaz.
- [ ] Test derlemesinde doğrulama adresi ile izin açıkça tanımlanır. Mevcut kaynakta `VERIFY_URL` boş ve `CHECKOUT_APPROVED` kapalıdır. Doğrulanamayan yanıtta ödeme tamamlanmaz.
- [ ] Üretim öncesi Google iptal/iade bildirimleri, bağlantısız/uzun süre açılmayan cihaz, üç günlük onay süresi, destek ve kalıcı veri yedekleme prosedürü gerçek hesapla sınanır. Arka uçtaki lisans testi kısıtına ve uygulamadaki ödeme kilidine ayrı yayın onayı gerekir.
