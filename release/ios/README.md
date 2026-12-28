# Son Sigorta V3.2 · iPhone ve TestFlight

[GitHub Actions](../../.github/workflows/ios-simulator.yml) içinden **Son Sigorta iPhone acceptance** çalışmasını elle aç ve `feat/idle-rework` dalını seç. Oyun kimliği `com.sonsigorta.game`, ürün sürümü `1.0.0`. Paketleyici giriş sahnesi olarak `res://ui/idle.tscn` bekler. Eski kampanya başlatıcısı, hazır kayıtlar ve kabul testleri hazırlama dizinine girmez. Build 4 eski oyuna aittir.

## Hangi işlem neyi doğrular?

| İşlem | Kapsam |
| --- | --- |
| `apple-status` | App Store Connect üzerinden kullanılan build numaralarını, Apple’ın işlemesini, altı ürünün durumunu, fiyatları, görselleri ve imza kimliğini salt okunur kontrol eder. |
| `simulator` | İki bağımsız iş çalıştırır. Biri StoreKitTest, diğeri Godot’un gerçek iPhone simülatör uygulamasıdır. |
| `local-store` | Sadece Xcode’un yerel StoreKit testi. Altı ürün, TRY etiketleri, doğrulanmış teslim, teslimden sonra bitirme, üç kalıcı hakkın geri yüklenmesi ve Reklamları Kaldır iade, iptal ve bekleme yolları. |
| `iphone-ui` | Godot uygulamasını simülatörde açar. İlk bağlantı, yeniden açma, reklam köprüsü, kayıt ve ekran görüntüleriyle sınırlıdır. |
| `device-archive` | İmzasız iPhoneOS arm64 arşivini ve bağlantı haritasını doğrular. |
| `testflight` | Elle seçilen yeni build numarasını Apple geçmişiyle karşılaştırır, mevcut profille imzalar. IPA ve yetkileri denetler, Apple’a doğrulatır, yükler ve işlemesini izler. |
| `owner-access` | İşlenmiş ve iç teste hazır seçili build’i yalnız hesap sahibinin grubuna ekler. |
| `metadata-plan` / `metadata-apply` | [Yeni idle metinlerini](idle_listing.json) ve isteğe bağlı görselleri sırasıyla kontrol eder veya izin verilen alanlara uygular. |
| `review-remove-ads` | İşlenmiş yeni build için yalnız Reklamları Kaldır inceleme görselini ve inceleme notunu kaydeder. |

Yalnız ekran geçişleri ve görseller değiştiğinde `iphone-ui` ile `qa_device=pro-max-previews` seçilebilir. Bu kip geçici kayıt klasörünü oluşturmak için ilk bağlantıyı yapar. Ardından TR ve EN şehir, plan ve mağaza ekranlarını simülatöre özel kayıtlarla açar. Yeniden açılış ve ödül testi atlanır. Bu sonuç tek başına reklam ödülü teslimini doğrulamaz.

TestFlight için önce `apple-status` çalıştır. Apple’ın bildirdiği en yüksek build numarasını aşan, kullanılmamış bir numara seç. Yükleme sırasında bağlantı kesilirse sonucu aynı salt okunur işlemle kontrol et. Yinelenen numaralar ikinci kez yüklenmez. İç test daveti, fiziksel telefona yükleme ve cihazdaki Sandbox ödemesi ayrı doğrulamalardır. Bu iş akışı App Review başvurusu veya herkese açık yayın yapmaz.

## Derleme ve imza

Apple ekibi için mevcut `SON_SIGORTA_APPLE_TEAM_ID` değişkeni, App Store Connect için `SON_SIGORTA_ASC_KEY_ID`, `SON_SIGORTA_ASC_ISSUER_ID` ve `SON_SIGORTA_ASC_PRIVATE_KEY` GitHub sırları kullanılır. Dağıtım anahtarı `SON_SIGORTA_DISTRIBUTION_KEY` sırrıdır. Mevcut `Son Sigorta App Store RC2` dağıtım profilinin ekip, süre, sertifika ve uygulama eşleşmesi denetlenir. İmza yalnız geçici anahtar zincirinde tutulur. Profil, özel anahtar, imzalı arşiv ve IPA GitHub artifact’i olarak paylaşılmaz.

macOS’ta Xcode 26 ve iOS SDK 26 veya üstü gerekir. Godot 4.7.2, resmi şablon paketi ve XcodeGen indirmeleri SHA-256 ile kontrol edilir. Çalıştırıcı yalnız Godot’un evrensel editör arşivini ve doğrulanmış `ios.zip` dosyasını yeniden kullanır. Derlenen simülatör kütüphanelerinin anahtarları mimariyi, Xcode ve SDK sürümlerini ve bağımlı kaynakları içerir. Intel sunucusu resmi x86_64 simülatör dilimini kullanır. Apple Silicon sunucusunda gerektiğinde aynı Godot revizyonundan arm64 dilimi derlenir.

## Reklamlar ve veri beyanı

[Google Mobile Ads 13.13.0](https://github.com/googleads/swift-package-manager-google-mobile-ads/blob/13.13.0/Package.swift) ve [UMP 3.1.0](https://github.com/googleads/swift-package-manager-google-user-messaging-platform/blob/3.1.0/Package.swift) arşivleri resmi Swift paketlerindeki SHA-256 değerleriyle doğrulanır. [Hazırlama betiği](ads/prepare.py) hedef dilimi seçer, [Google’ın SKAdNetwork listesini](https://developers.google.com/admob/ios/quick-start) ve SDK gizlilik beyanlarını yerleştirir. Xcode bağlantı haritasında hem StoreKit hem reklam köprüsü aranır.

Simülatör ve bu iç TestFlight adayı yalnız [Google’ın resmi test birimlerini](https://developers.google.com/admob/ios/test-ads) kullanır. Yayın için ayrı `archive` kipinde üretim birimleri seçilir. İç test adayı doğrudan App Review’a gönderilmemelidir. Her açılışta [UMP](https://developers.google.com/admob/ios/privacy) durumu sorgulanır. İzin yoksa reklam isteği çıkmaz. Gerektiğinde oyuncu ayarlardaki reklam tercihlerini yeniden açabilir. Uygulama, reklam ağının ödül geri çağrısını alana dek ödeme yapmaz. Ödül bildirimi cihazda tutulur, oyun işlemi kalıcı kayda yazdıktan sonra silinir. Sunucu tarafı ödül doğrulaması yoktur. Süreç ilk bildirimi almadan ölürse ödül kanıtı oluşmaz.

Kişiselleştirme, yayıncı birinci taraf kimliği ve SDK’nın konum izni üzerinden yaklaşık konum alması kapalıdır. Uygulama ATT istemez. SDK’nın Device ID alanındaki takip beyanı korunur. [SDK veri açıklamaları](https://developers.google.com/admob/ios/privacy/data-disclosure) ile gerçek paket raporunu, IP’den türetilebilen konumu, reklam verilerini, tanılamayı, kullanım verilerini ve kimlikleri birlikte değerlendir. App Privacy, yaş hedeflemesi, UMP mesajları, AdMob mağaza eşleştirmesi ve app-ads.txt durumlarını üretimden önce ayrı doğrula.

## Kanıtlar

XCTest, temiz profilde Çınar fırınını açar ve uygulamayı yeniden başlatır. İkinci açılışta hazırsa resmi test reklamının ödülünü izler. Bir ödülün teslimi için `ads.txt` içinde yerleşimle birlikte `reward`, ardından `acknowledged` ve izole kayıt raporunda bir işlenmiş hak aranır. Reklam sunulamaması, yükleme veya görüntüleme kendi başına ödeme kanıtı oluşturmaz.

TR ve büyük metinli EN ileri şehir kayıtları yalnız simülatör veri dizinine konur. Bu kayıtlarda Çınar saat kulesi, 23 prestij puanı ve açılmış işletmeler bulunur. İlk geçiş reklam ve yükseltme geometrisini kaydeder. İkinci geçişte simülatör reklam istemeden aynı şehri açar. Ücretli bir hak verilmez. iPhone 17 Pro için 1206 × 2622 ve varsa Pro Max için 1320 × 2868 beklenir. Her PNG’nin boyutu, yönü ve opak RGB biçimi doğrulanır.

- `son-sigorta-storekit-<run>` yerel StoreKitTest sonuçlarını içerir. Bu sonuçlar Sandbox işlemi sayılmaz.
- `son-sigorta-ios-evidence-<run>` sürümleri, açılış ve kayıt denetimlerini, native olayları ve gerçek oyun görsellerini içerir.
- `son-sigorta-app-store-iphone-<run>` her dil için şehir ve plan görüntülerini içerir.
- `son-sigorta-iap-review-<run>-<attempt>` yalnız fiyatın StoreKit ekranında göründüğü yakalamaları içerir.

[Mağaza hazırlığı](APP_STORE.md) adımlarında görselleri yüklemeden önce tek tek incele. Herhangi bir başarısız çalışmanın ürettiği dosyaları yayın kanıtı sayma.
