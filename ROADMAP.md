# Son Sigorta yol haritası

## Faz 1 · İlk devir

Çınar Mahallesi ile Pazar Yeri, hat anahtarlama, sipariş geliri, yerel geliştirmeler, TR/EN, sürümlü kayıt, ilk şebeke devri ve kalıcı batarya planı.

**Kabul ölçütü** — Oyuncu temiz profilden iki mahalleyi normal ekranlar üzerinden oynar. İlk devir bir kez +2 prestij verir. Batarya planı alındıktan sonra 100 taban gelirli iş 200 öder. Şarjlı batarya 6 üretimle 9 talebi karşılar. Vardiya ve enerji kayıttan geri gelir. [Faz 1 raporu](FAZ1_RAPORU.md)

## Faz 2 · İkinci besleme

Pazar Yeri’nde iki kalkış pencereli belediye sözleşmesi, ayrı A/B kapasitesi ve vardiyayı durduran hat planı var. İkinci devir İskele’yi açar. İskele’de oyuncu kendi trafo planını öğrenip cihazı kurar ve soğuk zincir yüklemesini tamamlar.

**Kabul ölçütü** — Yanlış dağılım ikinci pencerede A hattını 6/5 yükler. İki pencereyi karşılayan rota 6 E ile biter. İkinci devir bir kez +3 prestij verir. Toplam 5 prestij 100 taban gelirli siparişi 350’ye çıkarır. İskele, yükleme sonrasında kayıttan açılabilir. Faz 1’in aktif ve ödenmiş Pazar kayıtları güncel APK’da okunur. [Faz 2 raporu](FAZ2_RAPORU.md)

## Faz 3 · Dört mahallelik kampanya

Dört final Çınar’da Akşam sözleşmesi, Pazar’da Belediye sözleşmesi, İskele’de Son Feribot ve Sanayi’de Çift Vardiya. Son Feribot enerji bütçesiyle, Çift Vardiya ise Vardiya Panosu’nda makine başlangıçlarıyla çözülür. Kampanya bittiğinde Şebeke Ustası rozeti, serbest mahalle dönüşü ve tekrar siparişleri açılır.

**Kabul ölçütü** — Dört final normal akıştan bitirilebilir. Son Feribot’un iki geçerli rotası 24 ve 20 E harcar. Çift Vardiya’nın iki geçerli planı 4 saniyede 12 E ve 6 saniyede 6 E harcar. Üçüncü devir bir kez +4 prestij verir. Rozet ve mahallelerin kendi kasaları, ekipmanları ve atamaları yeniden açılışta geri gelir. [Faz 3 raporu](FAZ3_RAPORU.md)

## Faz 4 · Sunum ve erişilebilirlik

Mahalle minyatürlerinde Çınar’ın ağacı ve kemerli fırını, Pazar’ın tenteleri ve durakları, İskele’nin vinci ve rampası, Sanayi’nin fırın ve presi öne çıkıyor. Hat sınırı, Feribot rezervi ve makinelerin ortak çalışma aralığı ekranda açıklanıyor. Olay sesleri, ortam ve makine döngüleri, büyük metin ve azaltılmış hareket V3 kayıt biçiminde saklanıyor.

**Kabul ölçütü** — Pixel 8’de TR/EN, 1080 × 2400 ve 1080 × 1920, eski V3 üzerine kurulum, duraklatma ve dokunma. İzole Windows paketinde fareyle hat planı ve klavyeyle ayarlar/onay. Fiziksel telefon ve ilk deneme bulguları Faz 5 girdileridir. [Faz 4 raporu](FAZ4_RAPORU.md)

## Faz 5 · Oyuncu oturumları ve denge

0.4.0 ve 0.5.0 referans rotalarında ilk devir ve bataryanın ilk faydası ölçüldü. Doğrudan ilerleme, geçerli bir geliştirmeye erken harcama ve başarısız vardiyayı düzeltme yolları sınandı. Kasa açığı ve ek sipariş ana ekrana eklendi. Windows ve iki sanal CPU’lu Pixel 8 emülatöründe kare süreleri kaydedildi.

Teknik teslim mevcut. Oyuncu arşivi, doldurulabilir form, gözlemci protokolü ve üç hazır görev kullanıma hazır. Gerçek katılımcı sayısı **0**. Gerçek oturumlar ve fiziksel cihaz ölçümleri bekleniyor. [Faz 5 raporu](FAZ5_RAPORU.md) · [Oyuncu arşivi](build/playtest/SonSigorta-Faz5-Oyuncu-Testi.zip)

## Faz 6 · 1.0.0 RC1

Windows x64 dağıtım ZIP’i ile Android API 36 release AAB’si üretildi ve paketli oyun çalıştırıldı. Android QA güncellemesi aynı sertifikayla 0.5.0’dan V3 kayıtları devraldı. Paketli Windows adayında ilk devir, dört finalli kayıtta serbest mahalle dönüşü ve ilk Feribot ödemesinin tek sefer verildiği doğrulandı. Dil ve erişilebilirlik tercihleri ile ekonomi korundu.

Google Play ve App Store için TR/EN metinleri, gizlilik taslakları ve mağaza simgeleri hazır. Play upload imzası, hak sahibi ve destek/gizlilik bilgileri bekleniyor. iPhone preset ve derleme kılavuzu hazır, macOS/Xcode erişimi ve iPhone doğrulaması açık. Gerçek oyuncu oturumu **0**. Fiziksel Android ve iPhone testleri bekliyor. [Faz 6 raporu](FAZ6_RAPORU.md) · [Çıktı listesi](build/releases/1.0.0-RC1/CIKTILAR.md) · [Mağaza hazırlığı](build/releases/1.0.0-RC1/store/MAGAZA_KONTROLU.md)
