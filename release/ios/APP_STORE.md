# Son Sigorta · App Store 1.0.0 · Idle V3.2

Türkçe ve İngilizce mağaza açıklamaları, alt başlıklar, anahtar kelimeler, destek ve gizlilik bağlantıları için tek kaynak [idle_listing.json](idle_listing.json) dosyasıdır. [Ürün kataloğu](../../IAP_PRODUCT_CATALOG.md) satın alma kimliklerini ve onaylanmış baz fiyatları içerir. Uygulamadaki satın alma düğmeleri StoreKit’in bölgesel fiyatını gösterir.

## Yeni mağaza kaydı

1. [iPhone iş akışında](README.md) `metadata-plan` seç. Mevcut alanları ve eksikleri canlı App Store Connect kaydıyla karşılaştır. Uygulama metinleri için `metadata-apply` seçilebilir. Görsel alanlarını boş bırakmak yalnız metin kontrolü veya güncellemesi yapar.
2. Ekran görüntüleri için başarılı iPhone kabulünden `son-sigorta-app-store-iphone-<run>` arşivini indir. Sekmelerin, reklamların, ekran güvenli alanının ve yazıların görüntüyü kapatmadığını gözle denetle. Pro Max için `iphone-17-pro-max/tr/tr-cinar.png`, `tr/tr-plans.png` ve karşılık gelen İngilizce görseller kullanılır. Bunlar hazırlanmış ileri şehir kayıtlarından alınır.
3. Görseller uygun olduğunda `capture_run` için kabul çalışma numarasını ve `capture_sha256` için arşivdeki `SHA256SUMS.txt` dosyasının SHA-256 özetini kullan. Önce `metadata-plan` sonucunu incele. Sonra aynı kaynak ve girdilerle `metadata-apply` seç.
4. Reklamları Kaldır için ayrı `son-sigorta-iap-review-<run>-<attempt>` arşivindeki fiyat, etki ve geri yükleme yolunu gösteren gerçek mağaza görselini incele. `review-remove-ads` işlemine `capture_run`, bu kez doğrudan seçilen PNG’nin SHA-256 özeti ve işlenmiş yeni TestFlight build numarası verilir. Farklı bir görsel mevcutsa işlem onu silmeden durur.
5. `apple-status` ile sonucu yeniden oku. App Privacy, reklamlar, yaş beyanı, destek bağlantıları, Sandbox satın alma ve geri yükleme, izinler ve dağıtım birimleri denetlenmeden App Review’a gönderme. Bu iş akışları inceleme başvurusu yapmaz.

## Türkçe inceleme notu

Hesap açmak gerekmez. Çınar’da fırına elektrik verin. Kazandığınız parayla yeni bir işletmeyi bağlayın veya çalışan bir binaya dokunarak seviyesini yükseltin. Planlar düğmesi şebeke devrinden sonra kullanılabilen kalıcı yükseltmeleri listeler.

Sağ üstteki dişliye dokunun ve Mağaza · Reklamları Kaldır seçeneğini açın. İlk kartın fiyatına dokunarak Apple onay ekranına geçin. Bu tek seferlik ürün alt banner ve otomatik tam ekran reklamları kapatır. İsteğe bağlı ödüllü reklamlar kalır. Aynı Apple hesabında mağazanın altındaki Satın almaları geri yükle düğmesi kalıcı satın alımları geri alır.

Bakır ve Gece temaları görseldir. 250, 750 ve 2000 oyun parası paketleri ortak bakiyeye eklenir. Harcanmayan ücretli bakiye devir sonrasında korunur. Kullanılmış paketler geri yüklemeyle tekrar verilmez.

## App Review notes

No game account is required. Power the bakery in Çınar. Use its earnings to connect another building or tap an active building to upgrade it. Plans lists the permanent upgrades available with prestige points.

Tap the gear at the upper right and open Shop · Remove Ads. Tap the localized price on the first card to open StoreKit. This one-time purchase removes the bottom banner and automatic full-screen ads. Rewarded videos remain optional. On the same Apple Account, use Restore purchases at the bottom of the shop to retrieve permanent purchases.

Copper and Night themes are cosmetic. The 250, 750 and 2000 credit packs add coins to the shared wallet. Unspent paid credits survive a prestige reset. Restoring purchases does not issue consumables again.
