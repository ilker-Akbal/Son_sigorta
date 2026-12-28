# Son Sigorta V3.2 mağaza kataloğu

Uygulama kimliği iOS ve Android için `com.sonsigorta.game`, App Store Connect uygulama numarası `6843757817`. Her iki platform için aynı altı kimlik hedeflenir. Oyun fiyat etiketini cihazın mağazasından alır. Türkiye baz fiyatları yalnız yayın belgeleri ve Xcode’un yerel test verisi içindir. [Katalog](data/iap_products.json)

| Product ID | Apple türü | Google Play türü | TR ad | EN ad | TR açıklama | EN açıklama | Apple Türkiye baz fiyatı | Apple inceleme görseli |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `com.sonsigorta.game.remove_ads` | Non-consumable | One-time · kalıcı | Reklamları Kaldır | Remove Ads | Banner/tam ekran kalkar. Ödüllü reklamlar kalır. | Removes banner and forced ads. Rewarded ads remain. | 99,99 TL | Yeni görsel gerekli |
| `com.sonsigorta.game.cash250` | Consumable | One-time · tüketilir | 250 Kasa Parası | 250 District Credits | Seçili mahallenin kasasına 250 para ekler. | Adds 250 credits to the selected district. | 29,99 TL | RC2 geçmiş kaydı |
| `com.sonsigorta.game.cash750` | Consumable | One-time · tüketilir | 750 Kasa Parası | 750 District Credits | Seçili mahallenin kasasına 750 para ekler. | Adds 750 credits to the selected district. | 79,99 TL | RC2 geçmiş kaydı |
| `com.sonsigorta.game.cash2000` | Consumable | One-time · tüketilir | 2000 Kasa Parası | 2000 District Credits | Seçili mahalleye 2000 oyun parası ekler. | Adds 2000 credits to a chosen district. | 199,99 TL | RC2 geçmiş kaydı |
| `com.sonsigorta.game.theme_copper` | Non-consumable | One-time · kalıcı | Bakır Hat Teması | Copper Grid Theme | Şebeke arayüzüne bakır görünüm ekler. | Adds a copper look to the power grid. | 49,99 TL | RC2 geçmiş kaydı |
| `com.sonsigorta.game.theme_night` | Non-consumable | One-time · kalıcı | Gece Hat Teması | Night Grid Theme | Şebeke arayüzüne gece teması ekler. | Adds a night theme to the power grid. | 49,99 TL | RC2 geçmiş kaydı |

22 Aralık 2026’da Apple’da uygulama ve önceki beş ürün için 175 bölge, beş ürün için TR/EN metin eşleşmesi, Türkiye baz fiyatı ve inceleme görseli doğrulandı. Ürünlerin durumu `READY_TO_SUBMIT`. Google Play fiyatları ve dağıtımı ayrıca doğrulanmalıdır. [Apple kontrolü](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50918869032)

Mağazada tek adetlik satın alma seçeneği kullanılır. Kasa paketleri idle ortak kasasına eklenir. Harcanmamış satın alınan bakiye devirde kalır. Temalar görseldir. Reklamları Kaldır isteğe bağlı videoları etkilemez.

Product ID değişiklikleri satın alma defteri migrasyonu ve platformlararası regresyon testi gerektirir. Belgeyi yeniden üretmek için proje kökünde `python release/iap_catalog.py --write` çalıştır.
