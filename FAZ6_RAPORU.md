# Son Sigorta · Faz 6 yayın adayı

5 Aralık 2026 · **1.0.0 RC1** · Godot 4.7.2 · kayıt biçimi **V3**

Windows x64 dağıtım ZIP’i ve Android release AAB’si üretildi. Windows’ta ZIP’in içinden çıkarılan oyun, Android’de AAB’den türetilen APK seti çalıştırıldı. Windows Authenticode ve Android upload imzası açık. iPhone preset’i, ikon ve Mac derleme betiği hazır. Mac ve fiziksel mobil cihaz doğrulaması bekliyor. [Dosyalar, boyutlar ve SHA-256 değerleri](build/releases/1.0.0-RC1/CIKTILAR.md)

## Sürüm, kayıt ve denge

- Android kimliği `com.sonsigorta.game`, sürüm adı `1.0.0`, kod **6**. 0.5.0, yerelde bulunan en yüksek önceki Android kodu 5. iOS için Son Sigorta Bundle ID’si `com.sonsigorta.game`, pazarlama sürümü 1.0.0 ve ayrı build numarası **1** seçildi.
- Kayıt biçimi V3. Ekonomi ve kampanya değerleri Faz 5 ile aynı. Faz 5’in 36,07 saniyelik otomatik referansı, oyuncu hedefi veya fiyat değişikliği için kullanılmadı.
- `playtest/sonuclar` içinde yalnızca sonuç klasörünün README dosyası vardı. Doğrulanmış gerçek oturum **0**. Mevcut 0.5.0 oyuncu testi ZIP’i korunuyor. SHA-256 `7ffa6260149ec82ed33bdc2394f10c4757bd8ffa3304e91191d916bf1e2773da`. [Faz 5 oyuncu testi ZIP’i](build/playtest/SonSigorta-Faz5-Oyuncu-Testi.zip)

## Windows x64

[SonSigorta-1.0.0-RC1-Windows-x64.zip](build/releases/1.0.0-RC1/windows/SonSigorta-1.0.0-RC1-Windows-x64.zip) içindeki `SonSigorta.exe`, gömülü Godot paketi ve lisans bildirimiyle temiz bir dizine çıkarıldı. EXE aynı çalışma dizininden editör olmadan açıldı. PE kimliği Son Sigorta, AMD64. Dosya ve ürün sürümü 1.0.0.0. Authenticode durumu `NotSigned`.

| Doğrulama | Sonuç |
| --- | --- |
| Temiz profil | Çınar’da ilk fırın şalteri ve 6 oyun saniyesinde ilk 100 para. Ardından Çınar finali, ilk devir, Pazar’a +2 prestij ve 0 kasa ile giriş. |
| Gerçek 0.5.0 aktif Windows kaydı | 0.5.0 EXE ile yazılıp yedeklenen İskele V3 kaydı Devam Et’te 6. saniye, 410 kasa ve 12 E’den açıldı. Son Feribot 12. saniyede bir kez 980 ödedi. |
| Kapatma, yeniden açma ve makbuz | RC1 yeniden açıldı ve ödendiği andaki sıra 159 ile 1.390 kasa kaldı. Aynı makbuz ikinci ödeme yapmadı. |
| Dil ve erişilebilirlik | Klavyeyle Ayarlar açıldı. TR/EN görünümü, büyük metin, azaltılmış hareket, efekt ve ortam tercihleri ile Gizlilik panelinden geri dönüş kontrol edildi. |
| Tamamlanmış profil | Dört final, 9 prestij ve tek Şebeke Ustası rozeti. Sanayi 1.540 kasa ve 18 E, Pazar 1.100 kasa. Paket içindeki normal kampanya seçiminden Pazar’a gidildi, Sanayi’ye dönüldü ve iki mahallenin tam kayıtları ile profil verisi sırasıyla geri geldi. |

## Android

[Release AAB](build/releases/1.0.0-RC1/android/SonSigorta-1.0.0-RC1-unsigned.aab) Godot’un Gradle şablonuyla üretildi. Manifestte compile/target 36, min 24, dikey etkinlik ve `allowBackup=false` var. `arm64-v8a` ve `x86_64` içeriyor. Son Sigorta’ya ait önceden yapılandırılmış upload anahtarı bulunmadı. AAB imzasız. Mağaza paketi için kalan imza adımı, bu dosyayı Son Sigorta upload anahtarıyla imzalamak.

- Bundletool 1.18.3 AAB’yi doğruladı. [AAB’den üretilen x86_64 APK seti](build/releases/1.0.0-RC1/android/SonSigorta-1.0.0-RC1-Pixel8-x86_64-test.apks) Android Debug test sertifikasıyla imzalandı. Android 16, Pixel 8 Play emülatöründe temiz profilden açıldı. Uçak modunda ilk şalter açıldı, oyun dokuz saniye arka planda kaldı, dönüşte sipariş 2/6 saniyedeydi. Ana menüye kaydedilip süreç kapatıldı. Devam Et, 2/6 saniyeyi geri getirdi ve sipariş 100 ödedi.
- [QA debug APK](build/releases/1.0.0-RC1/android/SonSigorta-1.0.0-RC1-QA-debug.apk) ayrı Pixel 8’de 0.5.0’ın Godot debug sertifikasıyla `adb install -r` üzerinden yerinde kuruldu. Arşivlenen aktif V3 (sıra 153) ve tamamlanmış V3 (sıra 253) için iki kayıt yuvasının ham baytları korundu. İskele 6. saniyeden devam etti. 980 tek kez ödendi ve yeniden açılışta kasa 1.390, kayıt sırası 159 kaldı. Tamamlanmış veride Sanayi 1.540 ve 18 E, Pazar 1.100, dört final, 9 prestij ve tek rozet geri geldi.
- AAB `PAGE_ALIGNMENT_16K` belirtir. Dört native kitaplığın ELF LOAD bölümleri 16 KB hizalı. ARM64 ve x86_64 APK bölmeleri 16 KB ZIP hizalamasından geçti. Aynı x86_64 APK seti, `getconf PAGE_SIZE=16384` veren ayrı Android 16 Google APIs emülatöründe çalıştırıldı.
- Kaynak, DEX, manifest ve AAB varlık dizininde reklam, analiz veya ödeme SDK’sı, ağ ve hassas izin istekleri, test başlatıcısı, hazır kayıt, form, ekran kanıtı veya imzalama sırrı bulunmadı. V3 kayıt uygulama alanında kalıyor. [Android doğrulaması ve sertifikalar](build/releases/1.0.0-RC1/android/ANDROID_DOGRULAMA.md) · [Play hedef API gereksinimi](https://support.google.com/googleplay/android-developer/answer/11926878?hl=en-GB_ALL) · [Android 16 KB](https://developer.android.com/guide/practices/page-sizes)

## Temiz kampanya ve performans

Faz 1–5 testlerinin ve `campaign_ui.gd` temiz kampanya kontrolünün çıkış kodu 0. Temiz rotada normal ekranlarla dört final, üç devir, rozet, ek siparişler ve serbest mahalle dönüşü tamamlandı. Faz 1–3 testlerindeki kontrollü yazma hataları, kayıt geri alma ve devam senaryolarının parçasıydı.

**Ölçüm** — Faz 5’te kullanılan Android 16 Pixel 8 AVD, 2 sanal CPU, 1080 × 1920, 60 Hz, host GPU. Pazar belediye sözleşmesinin ikinci penceresinde aynı hazırlıklı kayıt ve canlı A 6/5 yükü. SurfaceFlinger’ın yalnızca oyun yüzeyinden verdiği gerçek sunum aralıkları birleştirildi. Her satır üç koşu.

| Derleme | Aralık | FPS | p95 | 33,3 ms üzeri |
| --- | ---: | ---: | ---: | ---: |
| Faz 5 tarihsel referans · 0.5.0 debug | 425 | 58,63 | 18,70 ms | 2 |
| Faz 6 ilk ölçüm · 1.0.0 RC1 QA debug | 423 | 58,32 | 20,41 ms | 6 |
| Faz 6 dönüşümlü eski paket · 0.5.0 debug | 424 | 58,33 | 20,56 ms | 6 |
| Faz 6 dönüşümlü aday · 1.0.0 RC1 QA debug | 423 | 58,35 | 20,48 ms | 6 |

İlk serideki p95 farkı, iki APK aynı oturumda dönüşümlü ölçülünce tekrarlanmadı. Bu sahne için performans kodu değiştirilmedi. Ölçüm debug derlemelerini ve sanal cihazı kapsar.

## iOS ve mağaza

- iOS preset’i iPhone, iOS 15.0+, dikey, Compatibility ve güvenli alan yerleşimini kullanır. Son Sigorta’ya ait opak 1024 × 1024 ikon hazır. Windows makinede macOS/Xcode ve projeye bağlı yetkili macOS CI yoktu. iPhone simülatörü ve cihaz çalışmadı, imzalı archive ya da IPA üretilmedi. Projeye ait Team ID, uygun Mac/Xcode, sertifika ve profil gerekiyor. [iOS komutları ve doğrulama](build/releases/1.0.0-RC1/ios/IOS_DERLEME.md) · [Apple SDK koşulları](https://developer.apple.com/support/upcoming-requirements/)
- TR/EN Play ve App Store metinleri, sürüm notları, inceleme akışı, iki mağaza ikonu, Google Play tanıtım grafikleri ve sekiz aday ekran görüntüsü hazır. Görüntüler gerçek release APK setinden, Android 16 Pixel 8 16 KB emülatöründe 1080 × 1920 alındı. Sonraki mahalleler için hazırlanan V3 kayıtları yalnızca test cihazına aktarıldı. App Store ekran görüntüleri gerçek iPhone çalıştırması bekliyor. [Mağaza teslimi ve açık alanlar](build/releases/1.0.0-RC1/store/MAGAZA_KONTROLU.md)
- Yerel oyun profili ve gönüllü gönderilen test formu ayrı gizlilik akışlarıdır. Google Play Veri Güvenliği ve Apple App Privacy taslakları hazır. Gerçek geliştirici/hak sahibi bilgisi, gizlilik ve destek adresleri ile Apple inceleme irtibatı gerekiyor. Ayarlar → Gizlilik içinde TR/EN bildirim var. Doğrulanmış yayıncı URL’si girilince çevrimiçi politika bağlantısı görünür. [Gizlilik ve beyan taslakları](build/releases/1.0.0-RC1/store/GIZLILIK-VE-BEYANLAR.md)

Fiziksel Windows bilgisayarda paket çalıştı. Fiziksel Android ve iPhone testi yapılmadı. Mağaza yüklemesi ve dağıtımı yerel teslimin dışındadır.

