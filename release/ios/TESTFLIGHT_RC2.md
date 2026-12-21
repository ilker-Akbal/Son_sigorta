# Son Sigorta RC2 · TestFlight teslimi

> 9 Aralık tarihli kaynak birleştirme kaydı. Güncel [iş akışı](README.md) ve [doğrulama sonuçları](../../IAP_TEST_REPORT.md) ayrı tutulur.

9 Aralık 2026. RC2 kaynakları ile PR #2 cihaz arşivi/yükleme altyapısını birleştiren dal: `release/rc2-testflight`.

## Hedef

| Alan | Değer |
| --- | --- |
| App Store Connect uygulaması | Son Sigorta · `6843757817` |
| Hesap / ekip | İlker Akbal · `4WNJT722WH` |
| Bundle ID | `com.sonsigorta.game` |
| Sürüm / planlanan ilk TestFlight build | `1.0.0` / `2` |
| Kaynak temel | RC2 `c6e25f9` ve TestFlight altyapısı `b37a9ff` |

App Store Connect kontrolünde henüz yüklenmiş derleme yoktu. Build numarası yükleme anında tekrar kontrol edilmeli; daha önce Apple tarafından kabul edilmiş bir numara yeniden kullanılmamalı.

## İş akışı

GitHub Actions → **Son Sigorta iPhone acceptance** → **Run workflow**. Dalı `release/rc2-testflight` seç.

- `simulator`: RC2 yerel StoreKit testini ve iki iPhone simülatörü kabulünü çalıştırır.
- `device-archive`: RC2 katalog ve kayıt kontrollerinden sonra ARM64 iPhoneOS arşivi üretir. Paket kimliği, sürüm/build, gizlilik manifesti ve native SonStoreKit köprüsünün uygulamaya bağlandığı doğrulanır. İmzasız arşiv kanıt olarak saklanır.
- `testflight`: aynı kaynak için cihaz arşivi üretir ve yalnız Son Sigorta ekibinin API anahtarıyla otomatik imza/yükleme dener. Bu seçenek elle seçilir. Yükleme sonrası Apple işleme sonucu ayrıca TestFlight ekranında doğrulanır.

Pull request koşusu sadece cihaz arşivini doğrular. Upload anahtarları PR işine verilmez. Kaynakta `addons`, SDK'ya uygun SonStoreKit derlemesi, `iOS RC2` preset'i ve V4 satın alma defteri korunur.

## GitHub ayarları

| Tür | İsim | 9 Aralık kontrolü |
| --- | --- | --- |
| Variable | `SON_SIGORTA_APPLE_TEAM_ID` | `4WNJT722WH` kayıtlı |
| Secret | `SON_SIGORTA_ASC_KEY_ID` | Kayıtlı |
| Secret | `SON_SIGORTA_ASC_ISSUER_ID` | Kayıtlı |
| Secret | `SON_SIGORTA_ASC_PRIVATE_KEY` | Eksik |

Özel anahtarın tamamı, PEM başlangıç/bitiş satırları dahil, yalnız GitHub Actions'ın yukarıdaki encrypted secret alanına girilir. Sohbete veya kaynak depoya konmaz. Secret değerleri bu kontrol sırasında okunmadı. CI, private key'i kısıtlı izinli geçici dosyaya yazar ve bitişte siler; API bilgileri Xcode konsolundan temizlenir. İmzalı yükleme çıktıları artifact olarak yayımlanmaz.

## Satın alma ve mağaza durumu

Apple'daki beş ürünün TR/EN metinleri, Türkiye baz fiyatları ve inceleme ekran görüntüleri kaydedilmiş durumda. Uygulama ve ürünler mevcut 175 ülke/bölge için ayarlı. Ürünler `Prepare for Submission` durumunda; inceleme kabulü veya canlı ödeme kanıtı yok.

Bu TestFlight entegrasyonu RC2'nin cihazdaki **kapalı satın alma kilidini** korur. Oyun, kampanya ve kayıtlar test edilebilir; cihazda ödeme başlatılması henüz açılmamıştır. Yerel StoreKit testi, Apple Sandbox/TestFlight ödeme kabulünün yerine geçmez. App Review gönderimi bu yükleme işinin kapsamında değildir.

## Doğrulama kaydı

- Godot `4.7.2.stable.official.ed1daf0bf` ile Faz 1–5, IAP ve temiz kampanya kontrolleri geçti.
- Faz 5 UI senaryosu ve kampanya için CI'daki `--fixed-fps 60` kullanıldı. İlk yerel Faz 5 çağrısında bu bayrak eksikti; doğru CI komutuyla tekrar başarılı oldu, oyun/test kodu değiştirilmedi.
- Play doğrulayıcısının 11 mevcut testi geçti; oyun ekonomisi ve satın alma kilidi değişmedi.
- Workflow YAML/operasyon koşulları, özel anahtarın yalnız manuel upload adımına verilmesi, katalog eşleşmesi ve shell sözdizimi kontrol edildi.
- İlk [macOS koşusunda](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/48401928754) katalog/kayıt regresyonları geçti, Xcode `ARCHIVE SUCCEEDED`, gizlilik manifesti `OK` ve `arm64` doğrulandı. Sonraki linker-map okuması, ASCII dışı baytlar için `awk` locale hatası verdi; koşunun genel sonucu başarısızdır.
- `334f232` düzeltmesi yalnız linker-map `awk`/`grep` okumasını byte moduna alır. Geçersiz UTF-8 içeren geçici örnekte canlı üç sembol kabul edildi; yalnız dead-stripped bölümdeki semboller reddedildi.
- Düzeltmenin [ikinci macOS koşusu](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/48403717921) **başarılı** tamamlandı. Doğrulanan kod `334f232a0504a2e60b3e1ab68d518eb04ce6cbf6`. Godot regresyonları, 85 IAP kontrolü ve 11 Play testi geçti. Xcode arşivi ve canlı native StoreKit bağlantısı doğrulandı; paket `com.sonsigorta.game`, sürüm/build `1.0.0 (2)`, platform iPhoneOS, mimari ARM64.
- [İmzasız cihaz arşivi](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/48403717921/artifacts/16334308019): GitHub artifact `16334308019`, 24.859.954 bayt, GitHub tarafından bildirilen SHA-256 `311b71d83679f7cee965e4e69ca8ab73988de689d5b96e01209df00dc90e2719`. Artifact 23 Aralık 2026'da sona erer; yeniden kaynaklardan üretilebilir. Bu arşiv TestFlight'a yüklenmiş veya imzalanmış bir IPA değildir.
- Apple'a imzalı yükleme henüz başlatılmadı. `SON_SIGORTA_ASC_PRIVATE_KEY` eklendikten sonra `testflight` operasyonu çalıştırılacak; App Store Connect işleme sonucu ayrıca doğrulanacak.
