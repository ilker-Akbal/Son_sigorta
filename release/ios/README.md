# iPhone simülatör kabulü

Son Sigorta 1.0.0 RC1 · `com.sonsigorta.game` · iOS build `1`

GitHub’da **Actions → Son Sigorta iPhone acceptance → Run workflow** ile başlat. GitHub deposunda **Settings → Secrets and variables → Actions → Variables** altındaki `SON_SIGORTA_APPLE_TEAM_ID` değerine bu oyuna ait on karakterli Apple Team ID’yi gir. Aynı adlı depo sırrı da okunabilir. Godot bu değeri Xcode projesini oluştururken ister. Simülatör derlemesinde kod imzalama kapalıdır. [GitHub Actions’ı elle çalıştırma](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow) · [Godot iOS dışa aktarma](https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_ios.html)

## Ön kontrol

Apple Silicon macOS runner, seçili Xcode ve iOS SDK sürümlerini kaydeder. Kurulu iPhone 17 Pro ve varsa iPhone 17 Pro Max modellerinden SDK ile uyumlu en yeni çalışma ortamını seçer. Godot 4.7.2 ve şablonlar sürüm özetiyle birlikte doğrulanır. Resmî iOS şablonunun gerçek arm64 simülatör arşivleri denetlenir. Faz 1–5 ve temiz kampanya yürütülür. XCTest ön kontrolü bir test ekranına dokunma girdisi gönderir, sonucu görüntüden okur ve PNG dönüşümünü sınar. Bu adımlar Apple Team ID’den bağımsızdır.

Simülatörün ilk açılışı en fazla 300 saniye beklenir. Süre aşılırsa açılış günlüğüyle birlikte açık bir altyapı hatası verilir. XCTest kabul şemasında debugger bağlantısı kapalıdır. Başarısız UI testinde tam `.xcresult` paketi ve ekleri kanıt arşivine alınır.

## Oyun ve görüntüler

- Çınar Türkçe ana menüden Yeni Oyun ile açılır. XCTest fırın kartına dokunur, devam eden ilk siparişi kaydedip uygulamayı sonlandırır. V3 kayıt durumu simülatör dizininden okunur. Oyun Devam Et ile açılır ve ilk 100 ödemeyi tamamlar. Sonuç, hem görüntü hem V3 durumuyla doğrulanır.
- İngilizce Çınar görüntüsü temiz uygulama verisinde, Ayarlar üzerinden dil değiştirilerek çekilir. Pazar, İskele ve Sanayi’nin test durumları temiz kampanya koşusundan üretilir. Bu test kayıtları yalnızca izole simülatördeki uygulama alanına kopyalanır. Pazar hatlarını dokunarak değiştirme, kısa karar panelini İngilizce büyük metinle açma ve görünen Vazgeç düğmesiyle geri dönme ayrıca doğrulanır.
- Başarılı koşu, her iPhone için dörder TR ve EN oyun görüntüsünü `son-sigorta-app-store-iphone-<run-id>` arşivine alır. iPhone 17 Pro 1206 × 2622, Pro Max 1320 × 2868 beklenir. Ölçüler gerçek yakalamadan okunur. PNG’ler ölçeklenmeden opak RGB’ye dönüştürülür. Ekran görüntülerinin varsa App Store Connect’e eklenmesi ayrı bir işlemdir. [Apple ekran görüntüsü boyutları](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)
- `son-sigorta-ios-evidence-<run-id>` arşivi araç sürümlerini, model ve çalışma ortamını, test sonuçlarını, V3 doğrulama özetlerini ve yakalanan kabul kanıtlarını taşır.

Mac’te aynı Xcode derlemesini tek başına almak için `SON_SIGORTA_APPLE_TEAM_ID` ve hedef `SON_SIGORTA_SIMULATOR_UDID` ile `bash release/ios/build.sh simulator` çalıştır. Yalnızca .app üretmek için `simulator-build` kullan. Fiziksel cihaz arşivi, dağıtım profili ve sertifikası olan Mac’te ayrı `archive` modudur. [Derleme betiği](build.sh)

## iPhone cihaz arşivi ve TestFlight

Son Sigorta için [App Store Connect kaydı](https://appstoreconnect.apple.com/apps/6843757817/testflight) `6843757817`, yayıncı ekibi `4WNJT722WH`, paket kimliği `com.sonsigorta.game`. Actions ekranındaki **Son Sigorta iPhone acceptance** iş akışında dalı ve işlemi seç.

| İşlem | Sonuç |
| --- | --- |
| `simulator` | İki simülatörde oyun kabulü ve mağaza görüntüleri. |
| `device-archive` | Genel iOS cihazı için imzasız ARM64 XCArchive. İş akışı paket kimliğini, platformu, aileyi, sürümü ve gizlilik manifestini kontrol eder. |
| `testflight` | İlker Akbal ekibinde otomatik imzalama ile cihaz arşivi ve App Store Connect'e yükleme. Apple işleme durumunu TestFlight sekmesinde gösterir. |

İlk yükleme için `build_number` alanına `1` gir. Apple o numarayı daha önce kabul ettiyse aynı sürüm için sonraki kullanılabilir pozitif numarayı seç. İmzalı yükleme adımı Apple'a bağlanırken aşağıdaki üç GitHub Actions deposu sırrını kullanır.

| Sır | Değer |
| --- | --- |
| `SON_SIGORTA_ASC_KEY_ID` | Bu ekibin App Store Connect takım API anahtarının Key ID değeri. |
| `SON_SIGORTA_ASC_ISSUER_ID` | App Store Connect → Users and Access → Integrations bölümündeki Issuer ID. |
| `SON_SIGORTA_ASC_PRIVATE_KEY` | Seçilen anahtara ait `.p8` dosyasının çok satırlı orijinal metni. |

Anahtar rolünün Son Sigorta için provisioning, cloud-managed distribution signing ve build yükleme yetkisini hesapta doğrula. Depo değişkeni `SON_SIGORTA_APPLE_TEAM_ID` bu ekibin Team ID değerini taşır. Anahtar runner üzerinde geçici bir dosyadan okunur. Deneme arşivinin dosya adında `unsigned` yer alır. Apple'a yüklenen derlemenin işlenme sonucunu App Store Connect'ten kontrol et. [Apple'ın otomatik imzalama ve komut satırından dağıtım açıklaması](https://developer.apple.com/videos/play/wwdc2021/10204/)
