# iPhone simülatör kabulü

Son Sigorta 1.0.0 RC2 · `com.sonsigorta.game` · iOS build `2`

GitHub’da **Actions → Son Sigorta iPhone acceptance → Run workflow** ile başlat. GitHub deposunda **Settings → Secrets and variables → Actions → Variables** altındaki `SON_SIGORTA_APPLE_TEAM_ID` değerine bu oyuna ait on karakterli Apple Team ID’yi gir. Aynı adlı depo sırrı da okunabilir. Godot bu değeri Xcode projesini oluştururken ister. Simülatör derlemesinde kod imzalama kapalıdır. [GitHub Actions’ı elle çalıştırma](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow) · [Godot iOS dışa aktarma](https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_ios.html)

## Ön kontrol

Apple Silicon macOS runner, seçili Xcode ve iOS SDK sürümlerini kaydeder. Kurulu iPhone 17 Pro ve varsa iPhone 17 Pro Max modellerinden SDK ile uyumlu en yeni çalışma ortamını seçer. Godot 4.7.2 ve şablonlar sürüm özetiyle birlikte doğrulanır. Resmî iOS şablonunun gerçek arm64 simülatör arşivleri denetlenir. Faz 1–5 ve temiz kampanya yürütülür. XCTest ön kontrolü bir test ekranına dokunma girdisi gönderir, sonucu görüntüden okur ve PNG dönüşümünü sınar. Bu adımlar Apple Team ID’den bağımsızdır.

Simülatörün ilk açılışı en fazla 300 saniye beklenir. Süre aşılırsa açılış günlüğüyle birlikte açık bir altyapı hatası verilir. XCTest kabul şemasında debugger bağlantısı kapalıdır. Başarısız UI testinde tam `.xcresult` paketi ve ekleri kanıt arşivine alınır.

## Oyun ve görüntüler

- RC2’nin normal uygulamasında XCTest Türkçe Mağaza’yı açar, yerel StoreKit köprüsünün hazır bildirimini, 250 Kasa Parası satırını ve geri yükleme düğmesini görür. Xcode’un StoreKitTest işlemleri yerel imzalı ayrı bir simülatör hedefinde çalışır. Xcode’un sayısal fiyat alanı bu geçici testte sıfırdır. Oyunun beş fiyatı da mağaza kararı bekler. [Apple’ın yerel test yapılandırması](https://developer.apple.com/documentation/xcode/setting-up-storekit-testing-in-xcode)
- Yerel StoreKit testi kendi macOS işinde çalışır. iOS 26.3–26.5 için belgelenmiş FB22237318 nedeniyle runner’da Xcode ve iOS 26.2 varsa bu ikili kullanılır. Oyun kabulü güncel SDK’nın simülatörlerini kullanır. Yerel satın alma testinin sürümü ve tam sonucu `son-sigorta-storekit-<run-id>` arşivindedir. [Apple geliştirici forumundaki hata kaydı](https://developer.apple.com/forums/thread/826971)
- Çınar Türkçe ana menüden Yeni Oyun ile açılır. XCTest fırın kartına dokunur, devam eden ilk siparişi kaydedip uygulamayı sonlandırır. Devam Et sonrasındaki ilk kare ve 100 oyun parası görüntülenir. V4 kayıtları, siparişin tam olarak kalan saniye kadar ilerleyip tamamlandığını ve ödülün tek kez yazıldığını doğrular.
- İngilizce Çınar görüntüsü temiz uygulama verisinde, Ayarlar üzerinden dil değiştirilerek çekilir. Pazar, İskele ve Sanayi’nin test durumları temiz kampanya koşusundan üretilir. Bu test kayıtları yalnızca izole simülatördeki uygulama alanına kopyalanır. Pazar hatlarını dokunarak değiştirme, kısa karar panelini İngilizce büyük metinle açma ve görünen Vazgeç düğmesiyle geri dönme ayrıca doğrulanır.
- Başarılı koşu, her iPhone için dörder TR ve EN oyun görüntüsünü `son-sigorta-app-store-iphone-<run-id>` arşivine alır. iPhone 17 Pro 1206 × 2622, Pro Max 1320 × 2868 beklenir. Ölçüler gerçek yakalamadan okunur. PNG’ler ölçeklenmeden opak RGB’ye dönüştürülür. Ekran görüntülerinin varsa App Store Connect’e eklenmesi ayrı bir işlemdir. [Apple ekran görüntüsü boyutları](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)
- `son-sigorta-ios-evidence-<run-id>` arşivi araç sürümlerini, model ve çalışma ortamını, test sonuçlarını, V4 doğrulama özetlerini ve yakalanan kabul kanıtlarını taşır.

Mac’te aynı Xcode derlemesini tek başına almak için `SON_SIGORTA_APPLE_TEAM_ID` ve hedef `SON_SIGORTA_SIMULATOR_UDID` ile `bash release/ios/build.sh simulator` çalıştır. Yalnızca .app üretmek için `simulator-build` kullan. Fiziksel cihaz arşivi, dağıtım profili ve sertifikası olan Mac’te ayrı `archive` modudur. [Derleme betiği](build.sh)
