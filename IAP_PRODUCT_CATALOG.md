# Son Sigorta RC2 mağaza kataloğu

Uygulama kimliği iOS ve Android için `com.sonsigorta.game`, App Store Connect uygulama numarası `6843757817`. Beş Product ID her iki mağazada aynıdır. Her satır ayrı bir fiyat kararı ve inceleme görseli bekliyor. Oyun ve bu matris aynı katalogu okur. [Kanonik katalog](data/iap_products.json)

| Product ID | Apple türü | Google Play türü | TR ad | EN ad | TR açıklama | EN açıklama | Gerçek yerelleştirilmiş fiyat | IAP inceleme görseli |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `com.sonsigorta.game.cash250` | Consumable | One-time · tüketilir | 250 Kasa Parası | 250 District Credits | Seçili mahallenin kasasına 250 para ekler. | Adds 250 credits to the selected district. | Bekleniyor (`price_pending`) | Bekleniyor |
| `com.sonsigorta.game.cash750` | Consumable | One-time · tüketilir | 750 Kasa Parası | 750 District Credits | Seçili mahallenin kasasına 750 para ekler. | Adds 750 credits to the selected district. | Bekleniyor (`price_pending`) | Bekleniyor |
| `com.sonsigorta.game.cash2000` | Consumable | One-time · tüketilir | 2000 Kasa Parası | 2000 District Credits | Seçili mahalleye 2000 oyun parası ekler. | Adds 2000 credits to a chosen district. | Bekleniyor (`price_pending`) | Bekleniyor |
| `com.sonsigorta.game.theme_copper` | Non-consumable | One-time · kalıcı | Bakır Hat Teması | Copper Grid Theme | Şebeke arayüzüne bakır görünüm ekler. | Adds a copper look to the power grid. | Bekleniyor (`price_pending`) | Bekleniyor |
| `com.sonsigorta.game.theme_night` | Non-consumable | One-time · kalıcı | Gece Hat Teması | Night Grid Theme | Şebeke arayüzüne gece teması ekler. | Adds a night theme to the power grid. | Bekleniyor (`price_pending`) | Bekleniyor |

Mağazada tek adetlik satın alma seçeneği kullanılır. Kasa paketleri ilk mahalle devrinden sonra açılır. Temalar görseldir. Atölye ve kampanya ödülleri oyun ekonomisine aittir.

Product ID değişiklikleri satın alma defteri migrasyonu ve platformlararası regresyon testi gerektirir. Belgeyi yeniden üretmek için proje kökünde `python release/iap_catalog.py --write` çalıştır.
