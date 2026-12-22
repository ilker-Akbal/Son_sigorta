# iPhone kabulü ve TestFlight

Son Sigorta 1.0.0 RC2 · `com.sonsigorta.game` · [TestFlight 1.0.0 (4)](https://appstoreconnect.apple.com/apps/6843757817/testflight/ios)

GitHub’da **Actions → Son Sigorta iPhone acceptance → Run workflow** ile başlat. GitHub deposunda **Settings → Secrets and variables → Actions → Variables** altındaki `SON_SIGORTA_APPLE_TEAM_ID` değerine bu oyuna ait on karakterli Apple Team ID’yi gir. Aynı adlı depo sırrı da okunabilir. Godot bu değeri Xcode projesini oluştururken ister. Simülatörde yerel çalıştırma imzası kullanılır. [GitHub Actions’ı elle çalıştırma](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow) · [Godot iOS dışa aktarma](https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_ios.html)

## İşlem seçimi

`release/rc2-storekit-testflight` dalında bir işlem seç. [Doğrulama raporu](../../IAP_TEST_REPORT.md) · [Dağıtım kontrol listesi](../../IAP_RELEASE_CHECKLIST.md)

- `apple-status` uygulama kimliğini, yükleme geçmişini, sürümü, ürün metinlerini, fiyatları, inceleme alanlarını ve iç test erişimini salt okunur denetler. Hesap bilgileri ve inceleme iletişim verileri günlüğe yazılmaz.
- `simulator` oyun kabulünü ve ayrı yerel StoreKit testini çalıştırır. Tanımlı ürünler cihazda Apple Sandbox üzerinden ayrıca doğrulanır.
- `iphone-ui` yalnız oyun ve ekran görüntüsü kabulünü tekrarlar. Apple Silicon kapasitesi doluysa `mac_host` olarak `intel` seçilebilir. Bu seçenek resmi şablondaki x86_64 simülatör kitaplığını kullanır. Her iki sunucuda cihaz çıktısı arm64’tür.
- `device-archive` imzasız arm64 cihaz arşivinde gerçek StoreKit köprüsünü, sürümü, kimliği ve paket sınırını doğrular. PR kontrolleri için imza anahtarı gerekmez.
- `testflight` mevcut sürüm ve build kayıtlarını yeniden kontrol eder. Kullanılmış veya daha düşük bir numarada yüklemeyi durdurur. Son Sigorta ekibinde oluşturulan arşivin imzasını ve dağıtım paketindeki yetkileri kontrol eder. Aynı IPA önce Apple tarafından doğrulanır, ardından yüklenir. Cihaz işi kampanyayı yeniden oynatmaz. Ardından Apple işleme durumunu sorgular. Zaman aşımında tekrar yüklemek yerine `apple-status` ile sonucu kontrol et.
- `owner-access` yalnız hesap sahibi tarafından elle başlatılır. İşlenmiş, süresi geçmemiş ve iç teste hazır build’i doğrular. Hesap sahibinin erişimi yoksa tek build ve tek kişi için otomatik dağıtımı kapalı bir iç test grubu oluşturur. Apple’ın gönderdiği davetin kabulü ve fiziksel kurulum ayrı durumlardır.

Apple işlemleri için depodaki `SON_SIGORTA_APPLE_TEAM_ID` değişkeni ile `SON_SIGORTA_ASC_KEY_ID`, `SON_SIGORTA_ASC_ISSUER_ID` ve `SON_SIGORTA_ASC_PRIVATE_KEY` sırları kullanılır. İmza dosyası geçici dizinde sınırlı izinle açılır ve iş sonunda silinir. İş akışı App Review başvurusu veya herkese açık yayın yapmaz.

## TestFlight dağıtım imzası

22 Aralık 2026’da [1.0.0 (4) yüklendi](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50929757090) ve [iç test başladı](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50931357351). Sonraki teslimden önce `apple-status` ile mevcut numaraları kontrol et. Yalnız kullanılmamış, daha yüksek bir build numarası seç. Bir sürümü yeniden kontrol etmek için yükleme işlemini başlatma.

`testflight` yalnız `Son Sigorta App Store RC2` profiliyle bağlı mevcut Apple Distribution sertifikasını kullanır. Ekip kimliği, süre, ürün kimliği ve özel anahtar eşleşmesi denetlenir. Dağıtım anahtarı depodaki `SON_SIGORTA_DISTRIBUTION_KEY` sırrından alınır. Profil ve sertifika Apple’dan indirilir. Her çalıştırmada geçici anahtar zinciri ve aktarım parolaları oluşturulur. İş akışı yeni bir sertifika oluşturmaz, mevcut sertifikayı veya profili iptal etmez.

Dağıtım özel anahtarı App Store Connect API anahtarından ayrıdır. Özel anahtarlar, profil ve sertifikalar kaynak ağacına eklenmez. CI’da yalnız geçici anahtar zinciri ve geçici dosyalar kullanılır. [Apple’ın App Store profili kılavuzu](https://developer.apple.com/help/account/provisioning-profiles/create-an-app-store-provisioning-profile/)

## Ön kontrol

macOS çalıştırıcısı seçili Xcode ve iOS SDK sürümlerini kaydeder. Kurulu iPhone 17 Pro ve varsa iPhone 17 Pro Max modellerinden SDK ile uyumlu en yeni çalışma ortamını seçer. Godot 4.7.2 ve şablonlar sürüm özetiyle birlikte doğrulanır. Şablon kitaplıklarında çalıştırıcı mimarisi kontrol edilir. Gerekli arm64 simülatör kitaplıkları aynı Godot revizyonundan derlenir. Önbellek mimari, Xcode, SDK ve kaynak özetine göre seçilir. Tam `simulator` koşusunda Faz 1–5 ve temiz kampanya yürütülür. `iphone-ui` yalnız Çınar’ın ilk devrine kadar ilerleyerek mağaza kaydını hazırlar. Tam koşuda XCTest ön kontrolü bir test ekranına dokunma girdisi gönderir, sonucu görüntüden okur ve PNG dönüşümünü sınar. Bu adımlar Apple Team ID’den bağımsızdır.

Simülatörün ilk açılışı en fazla 300 saniye beklenir. Süre aşılırsa açılış günlüğüyle birlikte açık bir altyapı hatası verilir. XCTest kabul şemasında debugger bağlantısı kapalıdır. Başarısız UI testinde tam `.xcresult` paketi ve ekleri kanıt arşivine alınır.

## Oyun ve görüntüler

- Yerel StoreKit testi iPhone 17 Pro’da beş Product ID’yi, ürün türünü ve StoreKit’in TRY fiyat etiketlerini kontrol eder. Beş doğrulanmış işlemin bitirilmesi, yalnız iki temanın geri yüklenmesi ve Bakır temanın iadesi sınanır. [Yerel StoreKit yapılandırması](https://developer.apple.com/documentation/xcode/setting-up-storekit-testing-in-xcode)
- Yalıtılmış simülatör için test verisi onaylı Türkiye baz fiyatlarıyla geçici olarak oluşturulur. Test verisi iPhoneOS paketine kopyalanmaz. FB22237318 nedeniyle Xcode ve iOS 26.2 mevcutsa bu ikili tercih edilir. [Apple geliştirici forumundaki hata kaydı](https://developer.apple.com/forums/thread/826971)
- Oyun kabulü ilk devri geçmiş Pazar kaydını yalnız simülatör verisine yerleştirir. Mağaza ve beş ürün ayrıntısı Türkçe ve büyük metinli İngilizce görüntülenir. Ürün ekranları `son-sigorta-iap-review-<run-id>-<attempt>`, bağımsız StoreKit test sonuçları `son-sigorta-storekit-<run-id>` arşivindedir.
- Çınar Türkçe ana menüden Yeni Oyun ile açılır. XCTest fırın kartına dokunur, devam eden ilk siparişi kaydedip uygulamayı sonlandırır. Devam Et sonrasındaki ilk kare ve 100 oyun parası görüntülenir. V4 kayıtları, siparişin tam olarak kalan saniye kadar ilerleyip tamamlandığını ve ödülün tek kez yazıldığını doğrular.
- İngilizce Çınar görüntüsü temiz uygulama verisinde, Ayarlar üzerinden dil değiştirilerek çekilir. Pazar, İskele ve Sanayi’nin test durumları temiz kampanya koşusundan üretilir. Bu test kayıtları yalnızca izole simülatördeki uygulama alanına kopyalanır. Pazar hatlarını dokunarak değiştirme, kısa karar panelini İngilizce büyük metinle açma ve görünen Vazgeç düğmesiyle geri dönme ayrıca doğrulanır.
- Tam simülatör koşusu her iPhone için dörder TR ve EN oyun görüntüsünü `son-sigorta-app-store-iphone-<run-id>` arşivine alır. iPhone 17 Pro 1206 × 2622, Pro Max 1320 × 2868 beklenir. Ölçüler gerçek yakalamadan okunur. PNG’ler ölçeklenmeden opak RGB’ye dönüştürülür. Ekran görüntülerinin varsa App Store Connect’e eklenmesi ayrı bir işlemdir. [Apple ekran görüntüsü boyutları](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)
- `son-sigorta-ios-evidence-<run-id>` arşivi araç sürümlerini, model ve çalışma ortamını, test sonuçlarını, V4 doğrulama özetlerini ve yakalanan kabul kanıtlarını taşır.

Mac’te aynı Xcode derlemesini tek başına almak için `SON_SIGORTA_APPLE_TEAM_ID` ve hedef `SON_SIGORTA_SIMULATOR_UDID` ile `bash release/ios/build.sh simulator` çalıştır. Yalnızca .app üretmek için `simulator-build` kullan. Fiziksel cihaz arşivi, dağıtım profili ve sertifikası olan Mac’te ayrı `archive` modudur. [Derleme betiği](build.sh)
