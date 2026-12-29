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

TestFlight için önce `apple-status` çalıştır. Apple’ın bildirdiği en yüksek build numarasını aşan, kullanılmamış bir numara seç. Yükleme sırasında bağlantı kesilirse sonucu aynı salt okunur işlemle kontrol et. Yinelenen numaralar ikinci kez yüklenmez. İç test daveti, fiziksel telefona yükleme ve cihazdaki Sandbox ödemesi ayrı doğrulamalardır. Bu iş akışı App Review başvurusu veya herkese açık yayın yapmaz.

## Derleme ve imza

Apple ekibi için mevcut `SON_SIGORTA_APPLE_TEAM_ID` değişkeni, App Store Connect için `SON_SIGORTA_ASC_KEY_ID`, `SON_SIGORTA_ASC_ISSUER_ID` ve `SON_SIGORTA_ASC_PRIVATE_KEY` GitHub sırları kullanılır. Dağıtım anahtarı `SON_SIGORTA_DISTRIBUTION_KEY` sırrıdır. Mevcut `Son Sigorta App Store RC2` dağıtım profilinin ekip, süre, sertifika ve uygulama eşleşmesi denetlenir. İmza yalnız geçici anahtar zincirinde tutulur. Profil, özel anahtar, imzalı arşiv ve IPA GitHub artifact’i olarak paylaşılmaz.

macOS’ta Xcode 26 ve iOS SDK 26 veya üstü gerekir. Godot 4.7.2, resmi şablon paketi ve XcodeGen indirmeleri SHA-256 ile kontrol edilir. Çalıştırıcı yalnız Godot’un evrensel editör arşivini ve doğrulanmış `ios.zip` dosyasını yeniden kullanır. Derlenen simülatör kütüphanelerinin anahtarları mimariyi, Xcode ve SDK sürümlerini ve bağımlı kaynakları içerir. Intel sunucusu resmi x86_64 simülatör dilimini kullanır. Apple Silicon sunucusunda gerektiğinde aynı Godot revizyonundan arm64 dilimi derlenir.

## Reklamlar ve veri beyanı

[Google Mobile Ads 13.13.0](https://github.com/googleads/swift-package-manager-google-mobile-ads/blob/13.13.0/Package.swift) ve [UMP 3.1.0](https://github.com/googleads/swift-package-manager-google-user-messaging-platform/blob/3.1.0/Package.swift) arşivleri resmi Swift paketlerindeki SHA-256 değerleriyle doğrulanır. [Hazırlama betiği](ads/prepare.py) hedef dilimi seçer, [Google’ın SKAdNetwork listesini](https://developers.google.com/admob/ios/quick-start) ve SDK gizlilik beyanlarını yerleştirir. Xcode bağlantı haritasında hem StoreKit hem reklam köprüsü aranır.

Simülatör ve `testflight` kipi yalnız [Google’ın resmi test birimlerini](https://developers.google.com/admob/ios/test-ads) kullanır. Yayın için `archive` ve imzalı yükleme yapan `app-store` kiplerinde üretim birimleri seçilir. Google test birimli iç test adayı doğrudan App Review’a gönderilmemelidir. Her açılışta [UMP](https://developers.google.com/admob/ios/privacy) durumu sorgulanır. `canRequestAds` izin verene ve aşağıdaki ATT akışı sonuçlanana dek reklam SDK’sı başlatılmaz. Gerektiğinde oyuncu ayarlardaki reklam tercihlerini yeniden açabilir. Uygulama, reklam ağının ödül geri çağrısını alana dek ödeme yapmaz. Ödül bildirimi cihazda tutulur, oyun işlemi kalıcı kayda yazdıktan sonra silinir. Sunucu tarafı ödül doğrulaması yoktur. Süreç ilk bildirimi almadan ölürse ödül kanıtı oluşmaz.

Kişiselleştirme, yayıncı birinci taraf kimliği ve SDK’nın konum izni üzerinden yaklaşık konum alması kapalıdır. UMP formundan sonra ATT hâlâ `notDetermined` ise uygulama aktifken Apple’ın sistem izni istenir; UMP kendi IDFA mesajıyla bu kararı zaten aldıysa ikinci pencere açılmaz. Türkçe ve İngilizce sistem açıklamaları pakete eklenir. Karar beklenirken SDK başlatılmaz ve reklam yüklenmez. Reddedilmiş veya kısıtlı izinle [Google’ın resmî IDFA’sız reklam yolu](https://developers.google.com/admob/ios/privacy/idfa) kullanılır; oyun, satın alma veya ödüllü reklam erişimi takip iznine şart koşulmaz. Sistem pencereyi kararsız kapatırsa aynı anda yeniden sorulmaz; uygulamaya sonraki dönüşte yeniden değerlendirilir.

Arka plana geçerken banner ve önceden yüklenen reklamlar temizlenir. Dönüşte ATT durumu yeniden okunur; izin kaldırılmışsa önceki izinle açık kalan reklam kapatılır. Kazanılmış yerel ödül makbuzları korunur. Yeni yükleme ve gösterimlerde UMP ve güncel ATT kararı yeniden kontrol edilir. İzin veren kullanıcılar için Google SDK’sının cihaz kimliğiyle takip beyanı korunur.

Godot’un kök gizlilik dosyası yalnız oyunun kendi beyanlarını taşır. Statik bağlanan Google Mobile Ads ve UMP için özgün dosyalar ayrı kaynak paketleri olarak imzadan önce eklenir. Uygulama kendi takip alan adına bağlanmıyor. SDK beyanlarından kök takip bayrağı türetme. Yeni takip alanları eklenirse [Apple TN3182](https://developer.apple.com/documentation/technotes/tn3182-adding-privacy-tracking-keys-to-your-privacy-manifest) uyarınca gerçek kullanımı yeniden değerlendir. Derleme, arşivdeki uygulamanın ve imzalı IPA içindeki uygulamanın üç dosyasını kaynaklarıyla karşılaştırır. Yerel test için `python3 -m unittest discover -s release/ios/ads` çalıştır.

[SDK veri açıklamaları](https://developers.google.com/admob/ios/privacy/data-disclosure) ile gerçek paket raporunu, IP’den türetilebilen konumu, reklam verilerini, tanılamayı, kullanım verilerini ve kimlikleri birlikte değerlendir. App Privacy, yaş hedeflemesi, yayımlanmış UMP mesajları, AdMob mağaza eşleştirmesi ve app-ads.txt durumlarını üretimden önce ayrı doğrula. UMP 2.5 ve üzerinde mesajı yapılandırılmamış uygulamada da `canRequestAds=true` dönebildiğinden yalnız bu değişken mesajların hazır olduğunu kanıtlamaz.

## Kanıtlar

XCTest, temiz profilde Çınar fırınını açar ve uygulamayı yeniden başlatır. İkinci açılışta hazırsa resmi test reklamının ödülünü izler. Bir ödülün teslimi için `ads.txt` içinde yerleşimle birlikte `reward`, ardından `acknowledged` ve izole kayıt raporunda bir işlenmiş hak aranır. Reklam sunulamaması, yükleme veya görüntüleme kendi başına ödeme kanıtı oluşturmaz.

TR ve büyük metinli EN ileri şehir kayıtları yalnız simülatör veri dizinine konur. Bu kayıtlarda Çınar saat kulesi, 23 prestij puanı ve açılmış işletmeler bulunur. İlk geçiş reklam ve yükseltme geometrisini kaydeder. İkinci geçişte simülatör reklam istemeden aynı şehri açar. Ücretli bir hak verilmez. iPhone 17 Pro için 1206 × 2622 ve varsa Pro Max için 1320 × 2868 beklenir. Her PNG’nin boyutu, yönü ve opak RGB biçimi doğrulanır.

- `son-sigorta-storekit-<run>` yerel StoreKitTest sonuçlarını içerir. Bu sonuçlar Sandbox işlemi sayılmaz.
- `son-sigorta-ios-evidence-<run>` sürümleri, açılış ve kayıt denetimlerini, native olayları ve gerçek oyun görsellerini içerir.
- `son-sigorta-app-store-iphone-<run>` her dil için şehir ve plan görüntülerini içerir.
- `son-sigorta-iap-review-<run>-<attempt>` yalnız fiyatın StoreKit ekranında göründüğü yakalamaları içerir.

[Mağaza hazırlığı](APP_STORE.md) adımlarında görselleri yüklemeden önce tek tek incele. Herhangi bir başarısız çalışmanın ürettiği dosyaları yayın kanıtı sayma.
