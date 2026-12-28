# Son Sigorta RC2 satın alma doğrulaması

## 22 Aralık 2026 · Mağaza ve iOS teslimi

Çalışma dalı `release/rc2-storekit-testflight`, [PR #6](https://github.com/ilker-Akbal/Son_sigorta/pull/6). Temel [PR #5](https://github.com/ilker-Akbal/Son_sigorta/pull/5) içindeki `4c7aef9`. Ürün kodu `8f0ae81` üzerinde doğrulandı. Sürüm `1.0.0`. Kimlik `com.sonsigorta.game`.

### Oyun ve kalıcılık

| Ortam | Kontrol | Sonuç |
| --- | --- | --- |
| Godot 4.7.2 · Windows | Faz 1–5, temiz kampanya | İlk 100, üç devir, kalıcı planlar, dört final, Şebeke Ustası, mahalleye dönüş ve 550 + 550 gelir geçti. Satın alma gerekmedi. |
| Godot · kayıtlar | V1 ve V2 aktif kayıtları ile üç eski Windows ve Android V3 kayıt çifti | V4’e geçiş ve kayıt bütünlüğü geçti. İşlem defteri ve tema seçimi yeniden açılışta korundu. |
| Godot · test sağlayıcısı | `tests/iap.gd` | 99 kontrol, eski kayıtlar eklenince toplam 114, sıfır hata. 250, 750 ve 2000 birim, kayıtlı hedef, iptal, onay bekleme, çevrimdışı durum, kısıtlama, tekrar deneme, çift teslimat, iki ayrı yazma hatası, iade ve yeniden başlatma sınandı. |
| Godot · yerleşim | `tests/shop_layout.gd` | İki ekran oranında TR ve büyük metinli EN için 101 kontrol. Yapay sağlayıcı, onaylı yerel test fiyatlarını yalnız ölçüm için kullandı. |
| Xcode 26.2 · iOS 26.2 · iPhone 17 Pro simülatörü | [Yerel StoreKitTest](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50921334554/job/157193840051) | Beş ürün, TRY fiyat etiketleri, beş doğrulanmış işlem ve açık `finish` çağrısına kadar bekleme geçti. Geri yükleme yalnız iki temayı getirdi. Bakır temanın iadesi doğrulandı. |
| Windows x64 | Release açılışı ve gömülü paket denetimi | İzole kayıt dizininde başlatma geçti. Satın alma ve geri yükleme sunulmadı. Kayıtlı temalar seçilebildi. |
| Android | Play doğrulayıcısı ve Billing 9.1.0 | 11 Python testi, debug ve release AAB denetimleri geçti. Pixel 8 API 36 emülatöründe yerel test imzalı APK seti eski Çınar kaydını 100 kasa ile açtı. Menü ve duraklatmada ödeme yok. Yazılımsal SwiftShader sınırına takılan görüntü için aynı paket ana makinenin GPU’suyla doğrulandı. |
| Android · gerçek Play | HTTPS doğrulama ortamı ve kapalı test | Erişim yok. `VERIFY_URL` boş ve `CHECKOUT_APPROVED` kapalı. Lisans hesabı, yetkili sunucu ve test dağıtımı gerekiyor. |

### TestFlight 1.0.0 (4)

[36c042b9cbc436e453197af78f76b2cbc827eba4](https://github.com/ilker-Akbal/Son_sigorta/commit/36c042b9cbc436e453197af78f76b2cbc827eba4) kaynaklı [TestFlight çalışması](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50929757090) başarılı. Xcode 26.6, iPhoneOS SDK 26.5, arm64 ve Godot 4.7.2 ile alındı. Paket kimliği `com.sonsigorta.game`, Apple uygulama numarası `6843757817`.

| Aşama | Kanıt |
| --- | --- |
| Manuel dağıtım imzası | Son Sigorta için bir Apple Distribution sertifikası ve `Son Sigorta App Store RC2` profili oluşturuldu. Profil `ACTIVE`. Sertifika 22.12.2026 02.45, profil 22.12.2026 02.55 başlangıçlı. Her ikisinin bitişi 22.12.2027 02.45 (Türkiye saati). |
| Arşiv ve IPA | StoreKit bağlantısı, uygulama kimliği, sürüm, ekip, imza, dağıtım profili, uygulama yetkileri ve Apple paket doğrulaması geçti. Sertifika ve profil geçici anahtar zinciri üzerinden kullanıldı. Mevcut sertifikalar iptal edilmedi. |
| Apple’a aktarım | Yükleme hatasız, tek uyarı 90725. Apple Nisan 2027’den itibaren iOS 27 SDK isteyeceğini bildirdi. [İşleme sırasında](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50930585320) `PROCESSING`, sonunda `COMPLETE`, `VALID` ve `READY_FOR_BETA_TESTING`. |
| İç test | [Yalnız hesap sahibine erişim](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50931195484) sağlandı. [Apple sorgusu](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50931357351) `IN_BETA_TESTING`, grup yalnızca 4 numaralı build’e bağlı. Hesap sahibi TestFlight’tan iPhone’a kurduğunu bildirdi. |
| Sonraki derlemeler | Tek seferlik sertifika ve profil oluşturma kodu teslimden sonra kaldırıldı. [Mevcut profil ve sertifika](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50931879160) Apple’dan salt okunur olarak kontrol edildi. Uyuşmazlıkta işlem durur. Yeni bir IPA veya ikinci yükleme yapılmadı. |

### Önceki yükleme denemeleri ve hesap kontrolü

- [Hesap kontrolü](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50922799097) beş ürünün türünü, TR/EN ad ve açıklamalarını, Türkiye fiyatlarını ve kayıtlı inceleme görsellerini doğruladı. Uygulama ve her ürün için 175 bölge. Ürünler `READY_TO_SUBMIT`.
- [Build 2 iPhoneOS arşivi](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50921332241) Xcode 26.6 ve iPhoneOS SDK 26.5 ile üretildi. arm64, minimum iOS 15, StoreKit bağlantısı ve gömülü oyun metinleri kontrol edildi. [Yükleme](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50923120555) Apple paket analizinde `Invalid Signature` ile reddedildi. [Yükleme kaydı](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50923850524) `AWAITING_UPLOAD` gösterdi. Numara tekrar kullanılmadı.

- [Build 3 · 237a88f](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50925830477) için arşiv, IPA dışa aktarma, yerel imza, ekip ve dağıtım profili denetimi geçti. Apple analiz sırasında ana çalıştırılabilir dosyayı `90035 Invalid Signature` ile reddetti. [Apple durum sorgusu](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50927808475) hem 2 hem 3 numaralarını kaydetti. 3 numaralı yükleme `AWAITING_UPLOAD`, TestFlight build’i görünmüyor. Xcode’un Nisan 2027 için verdiği SDK 27 uyarısı ayrıca kaydedildi.
- [Build 4 otomatik imza · cb8fba2](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50928159773) sırasında Xcode ekipte kayıtlı cihaz bulamadığı için `com.sonsigorta.game` adına iOS App Development profili oluşturamadı. Arşiv aşaması durdu ve Apple’a yükleme başlamadı. [İmza seçenekleri](release/ios/README.md)
- Oyun, kayıt ve mağaza kaynakları `8f0ae81` sonrasında değişmedi. Sonraki çalışmalar imza, CI, hedefli ekran kabulü ve belgelerle sınırlı tutuldu. `f395d92` içindeki 101 kontrol yerel ekran ölçümüne ait.

### Uygulama sayfası ve cihaz testi

Apple’daki iOS sürüm sayfası `1.0 PREPARE_FOR_SUBMISSION` durumunda. Türkçe açıklama, anahtar sözcükler, destek ve gizlilik URL’leri, uygulama ekran görüntüleri, kategori, yaş derecesi, telif ve inceleme iletişimi eksik. İnceleme notları, tanıtım metni ve alt başlık boş. İngilizce uygulama yerelleştirmesi yok. [Metinler](release/ios/APP_STORE.md) kaynakta hazır. Uygun build ve ilk beş IAP, gönderimden önce sürüme bağlanmalı. App Review’a gönderim ve genel yayın yapılmadı.

Fiziksel cihazda Apple Sandbox fiyat sorgusu, onay, iptal, bekleme, bağlantı kesintisi, yeniden açılış, iade ve ikinci cihazda tema geri yükleme ayrıca kaydedilmeli. Yerel StoreKitTest, oyun test sağlayıcısı ve App Store Connect ürün kayıtları bu sonuçların yerine geçmez.

---

## Önceki RC2 doğrulamasının tarihsel kaydı

## Oyun ve kayıt testleri

Godot `4.7.2.stable.official.ed1daf0bf` ile `--headless --fixed-fps 60 --path . --script res://tests/iap.gd` satın alma durumlarını, kalıcılığı, platform arayüzünü ve mağaza düğmelerini sınar. Depodaki verilerle 85 kontrol geçti. Üç eski Windows/Android V3 kayıt çiftinin kopyaları `-- --v3-dir=<dizin>` ile eklendiğinde 100 kontrol geçti. Kaynak kayıtlar okunur, migrasyon geçici dizinde yürütülür.

| Kapsam | Gözlenen sonuç |
| --- | --- |
| Katalog | İki platformda aynı beş SKU, üç tüketilebilir ve iki kalıcı tema. TR/EN ad ve açıklama uzunlukları geçerli. |
| Teslimat | İlk devir öncesi kasa paketi kilitli. 250, 750 ve 2000 paketleri seçilen mahalleye tam tutarda yazıldı. Aktif vardiyanın sayacı ve hedefleri korundu. |
| Bekleyen, iptal, hata, çevrimdışı | Tümü sıfır kredi. Genel bir olay veya yalnız ürün kimliği teslimat başlatamadı. |
| Kapanma ve çift bildirim | İstek ile onay arasında yeniden açma, iki ayrı disk yazısında hata, yeniden deneme ve en yeni yuvanın bozulması sonrasında tek ödeme. |
| Tema ve iade | Temanın yeni kurulumda doğrulanmış geri yüklemesi, seçimi ve iadesi geçti. Geç gelen eski bildirim iptal edilmiş hakkı açmadı. |
| Play doğrulayıcısı | `python -B -m unittest discover -s tests -p test_play_verifier.py -v` ile 11 test geçti. Google yanıtları test sırasında simüle edildi. Eşzamanlı istek, servis yeniden açılması, yanlış ürün/kurulum, belirsiz tüketim durumu, iade, bekleme ve Google API hatası kapsandı. |
| Ücretsiz kampanya | `phase1`–`phase5` ve `campaign_ui` aynı Godot komutuyla geçti. Normal arayüzden üç devir, dört final, 9 prestij ve bir rozet. |

Temalarda değişen çizgi renklerinin kendi koyu dış çizgisine göre sRGB kontrast oranları hesaplandı. Bakır temada A ve B için 3,50 ve 5,22, Gece temasında 6,59 ve 9,36 bulundu. A/B harfleri, daire/kare işaretleri ve kesinti çizgileri ortak çizim kodunu kullanır. Atölye ve mahalle ekonomisini tanımlayan `data/grid.json`, RC1 ile aynı Git nesnesidir.

HTTP denemesinde yerel doğrulayıcıya istemcinin seçtiği ürün kimliğiyle `POST /verify` gönderildi. Servis 400 ve boş JSON nesnesi döndürdü. Bu deneme Google hesabı kullanmadı.

Windows Release dışa aktarımı `godot --headless --path . --export-release "Windows RC2" build/releases/1.0.0-RC2/windows/SonSigorta.exe` ile tamamlandı. Oyun ayrı kayıt dizininde `--headless --quit-after 30` ile açıldı ve hatasız kapandı. Gömülü pakette katalog ve mağaza arayüzü bulundu. Test sağlayıcısının yolu, yapay fiyat etiketi ve Android AAR dosyası pakette bulunmadı.

## Android 16 emülatörü

Godot 4.7.2, JDK 17 ve bundletool 1.18.3 ile `com.sonsigorta.game` 1.0.0 (7), `0632b454110fac3d2a5edcda3e362c8506e27454` kaynaklarından derlendi. Sonraki commit’ler iOS testleri ve belgeleriyle sınırlıdır. Pixel 8 emülatörü Android 16, API 36 ve x86_64 kullanıyordu. Google Play Billing 9.1.0 her iki pakette bulundu. `bundletool validate`, izinler, beş katalog kaydı ve Play eklentisinin DEX kaydı iki pakette de geçti. Yayın AAB’si imzasızdır. Emülatöre kurmak için bundletool ile çıkarılan APK’lar aynı yerel test anahtarıyla imzalandı.

| AAB | SHA-256 |
| --- | --- |
| Debug | `dc73826e982a5727935056d5d7c60f47fd3080c81bc18514afad87a42da27e25` |
| Release | `13a0b3beb525846e26cb93265be3ec87cc2f499393ba3333969c19c778cc984d` |

```text
godot --headless --path . --export-debug "Android Release RC2" build/releases/1.0.0-RC2/android/debug.aab
godot --headless --path . --export-release "Android Release RC2" build/releases/1.0.0-RC2/android/release.aab
python -B release/play/check_bundle.py --bundletool <bundletool.jar> --debug build/releases/1.0.0-RC2/android/debug.aab
python -B release/play/check_bundle.py --bundletool <bundletool.jar> build/releases/1.0.0-RC2/android/release.aab
```

1. Debug AAB’den kurulan oyunda İngilizce mağaza açıldı. Temiz kurulumda beş ürün listelendi. Mağaza fiyat vermediği sürece ödeme düğmeleri kapalı kaldı.
2. Türkçe ve büyük yazı seçildi. Çınar’da fırının şalteri açıldı ve vardiya kaydedildi. Diskteki kayıtta 11 saniye, 2/6 ekmek, sıfır kasa parası ve sıfır satın alma vardı.
3. Release AAB’den oluşturulan paketler aynı kurulumun üstüne yüklendi. **Devam Et** aynı vardiyayı 2/6’dan açtı. Fırın tamamlanınca normal oyun ödülü olan **100** kasada göründü. Release mağazasında büyük yazıyla iki temaya kaydırma, geri yükleme düğmesi ve Android geri tuşu denendi. Oyun sürecinin kaydında betik hatası, eksik JNI metodu veya çökme görülmedi.

Yerel kanıt arşivi `build/releases/1.0.0-RC2/IAP-QA-kanitlari.zip` içinde altı emülatör görüntüsü, kayıt sayaçlarının özeti, iki AAB denetimi ve regresyon günlükleri bulunur. Arşivin SHA-256 değeri `258e4b37b3d80ee616255d6a623d91a395d7b8d2d039fed5e9d5c05a05e3d087`. Kaynak kayıtlar ve derleme paketleri arşive dahil edilmedi.

## iPhone simülatöründe oyun kabulü

Xcode’un yerel StoreKitTest oturumunda beş gerçek ürün kimliği sorgulandı. 250 Kasa Parası ve Bakır Hat Teması için köprü doğrulanmış işlem ve özgün satın alma niyetini döndürdü. İşlemler oyundan bitirme çağrısı gelinceye kadar `Transaction.unfinished` içinde kaldı. Geri yükleme yalnız Bakır temasını getirdi. XCTest aynı temanın iadesini başlattı ve doğrulanmış geri alma bildirimini aldı. Simülatöre özel, ücretsiz test oturumu kullanıldı. Yayın uygulamasında beş ürün hâlâ `price_pending`.

Bu test iPhone 17 Pro’da iOS 26.2 ve Xcode 26.2 (17C52) ile `68b739f1ea84a36604ff53475491896161a2e33f` üzerinde geçti. iOS 26.5 yerel test mağazası yapılandırma dosyasını açarken `SKInternalErrorDomain Code=3` verdiği için satın alma testi 26.2 üzerinde ayrı bir macOS işinde çalışır. [StoreKit işlem günlüğü ve araç sürümleri](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/48168720271/artifacts/16221573188) · [Apple hata kaydı](https://developer.apple.com/forums/thread/826971)

9 Aralık 2026 tarihli çalışmada (Türkiye saati) her iki iş de `68b739f1ea84a36604ff53475491896161a2e33f` üzerinde geçti. Oyun, macOS 26.7.2 arm64 üzerinde Godot 4.7.2, Xcode 26.6 (17F113), iOS 26.5 SDK ve XcodeGen 2.49.0 ile derlendi. StoreKit 2 köprüsü hem simülatör hem iOS 15 cihaz hedefi için derlendi. İki simülatöre kurulan Release uygulamasının mimarisi arm64, asgari iOS sürümü 15.0. [Başarılı Actions çalışması](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/48168720271)

| iOS 26.5 simülatörü | PNG boyutu | Kapatmadan önce | Devam Et sonrası ilk görüntü | Tamamlanan sipariş |
| --- | --- | --- | --- | --- |
| iPhone 17 Pro | 1206 × 2622 | 9 saniye, 5/6 ekmek, kasa 0 | Fırın 5/6, kasa 0 | 10. saniyede 6/6, kasa 100 |
| iPhone 17 Pro Max | 1320 × 2868 | 9 saniye, 5/6 ekmek, kasa 0 | İlk sipariş tamamlanmış, kasa 100 | 10. saniyede 6/6, kasa 100 |

XCTest Türkçe ana menüden Mağaza’yı açtı. App Store ibaresi, 250 Kasa Parası, geri yükleme düğmesi ve ana menüye dönüş doğrulandı. Ardından Yeni Oyun ile Çınar’a girildi, fırının şalteri açıldı ve aktif vardiya oyun menüsünden kaydedildi. Süreç sonlandırılıp oyun yeniden açıldı. İki cihazda da V4 kayıt sıra numarası 11’den 12’ye ilerledi ve ilk sipariş kasaya tam bir kez 100 oyun parası ekledi. Pro Max’te ödeme, Devam Et sonrasındaki ilk görüntü alınırken tamamlanmıştı. Kalan bir saniye ve tek ödül her iki cihazın disk kaydında da doğrulandı. [Kayıt sayaçları, ödeme görüntüleri ve XCTest günlükleri](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/48168720271/artifacts/16225997832)

Çınar’ın Türkçe ve İngilizce görüntüleri temiz oyun verisiyle, fırının şalterine dokunularak alındı. Pazar’ın A/B hat planı, İskele’nin Son Feribot bütçesi ve Sanayi’nin Vardiya Panosu için test kayıtları yalnız izole simülatörlere kondu. İngilizce büyük yazıda iki cihazda da panel başlığı ve alttaki **Apply and start** düğmesi güvenli alan içinde görüldü. **Cancel** oyuna döndürdü. Dört mahallenin 16 PNG’si ayrı ayrı ölçüldü ve görsel olarak incelendi. Hepsi dikey, opak RGB. Türkçe karakterler ve alt düğmeler okunuyor. Görüntü arşivinin SHA-256 değeri `4f952b9780069845e909fd9bcc3263db2aae927222650ff547851e8b4d02b3be`. [TR/EN oyun görüntüleri](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/48168720271/artifacts/16226032797)

Özellik dalındaki kabul çalışması şu komutla yeniden başlatılabilir.

```sh
gh workflow run ios-simulator.yml --repo ilker-Akbal/Son_sigorta --ref feat/optional-iap-shop
```

## Mağaza hesabı gerektiren kabul

| Ortam / iş | Durum |
| --- | --- |
| Apple Sandbox ve TestFlight ile bu RC2’nin gerçek mağaza akışı | **BLOCKED** · Ürün, fiyat ve sandbox test hesabı ile uçtan uca doğrulama bekliyor. |
| Google Play kapalı test kanalı ve lisans test hesabı | **BLOCKED** · Test kanalına imzalı RC2, ürün yapılandırması ve çalışan doğrulama servisi bekliyor. |
| IAP inceleme görselleri ve beş bağımsız ürün fiyatı | **BLOCKED** · Hesap sahibinin kararları ve gerçek mağaza görüntüleri bekliyor. |
| Fiziksel cihaz, imzalı mağaza dağıtımı ve App Review | Bu RC2 için yapılmadı. |

Yerel simülasyon, Xcode’daki test mağazası ve oturum açılmış platform sandbox’ı farklı kanıtlar üretir. Yayın engelleri ve ödeme kilitleri ayrıca izlenir. [Yayın kontrol listesi](IAP_RELEASE_CHECKLIST.md)
