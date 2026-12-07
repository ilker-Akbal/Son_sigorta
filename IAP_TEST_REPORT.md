# Son Sigorta RC2 satın alma doğrulaması

## Yerel testler

Godot `4.7.2.stable.official.ed1daf0bf` ile `--headless --fixed-fps 60 --path . --script res://tests/iap.gd` satın alma durumlarını, kalıcılığı, platform arayüzünü ve mağaza düğmelerini sınar. Üç eski Windows/Android V3 kayıt çiftinin kopyaları `-- --v3-dir=<dizin>` ile eklendiğinde 100 kontrol geçti. Kaynak kayıtlar okunur, migrasyon geçici dizinde yürütülür.

| Kapsam | Gözlenen sonuç |
| --- | --- |
| Katalog | İki platformda aynı beş SKU, üç tüketilebilir ve iki kalıcı tema. TR/EN ad ve açıklama uzunlukları geçerli. |
| Teslimat | İlk devir öncesi kasa paketi kilitli. 250, 750 ve 2000 paketleri seçilen mahalleye tam tutarda yazıldı. Aktif vardiyanın sayacı ve hedefleri korundu. |
| Bekleyen, iptal, hata, çevrimdışı | Tümü sıfır kredi. Genel bir olay veya yalnız ürün kimliği teslimat başlatamadı. |
| Kapanma ve çift bildirim | İstek ile onay arasında yeniden açma, iki ayrı disk yazısında hata, yeniden deneme ve en yeni yuvanın bozulması sonrasında tek ödeme. |
| Tema ve iade | Temanın yeni kurulumda doğrulanmış geri yüklemesi, seçimi ve iadesi geçti. Geç gelen eski bildirim iptal edilmiş hakkı açmadı. |
| Play doğrulayıcısı | `python -B -m unittest discover -s tests -p test_play_verifier.py -v` ile 11 test geçti. Google yanıtları test sırasında simüle edildi. Eşzamanlı istek, servis yeniden açılması, yanlış ürün/kurulum, belirsiz tüketim durumu, iade, bekleme ve Google API hatası kapsandı. |
| Ücretsiz kampanya | `phase1`–`phase5` ve `campaign_ui` aynı Godot komutuyla geçti. Normal arayüzden üç devir, dört final, 9 prestij ve bir rozet. |

## Mağaza hesabı gerektiren kabul

| Ortam / iş | Durum |
| --- | --- |
| Apple Sandbox ve TestFlight ile bu RC2’nin gerçek mağaza akışı | **BLOCKED** · Ürün, fiyat ve sandbox test hesabı ile uçtan uca doğrulama bekliyor. |
| Google Play kapalı test kanalı ve lisans test hesabı | **BLOCKED** · Test kanalına imzalı RC2, ürün yapılandırması ve çalışan doğrulama servisi bekliyor. |
| IAP inceleme görselleri ve beş bağımsız ürün fiyatı | **BLOCKED** · Hesap sahibinin kararları ve gerçek mağaza görüntüleri bekliyor. |
| Fiziksel cihaz, imzalı mağaza dağıtımı ve App Review | Bu RC2 için yapılmadı. |

Yerel simülasyon, Xcode’daki test mağazası ve oturum açılmış platform sandbox’ı farklı kanıtlar üretir. Yayın engelleri ve ödeme kilitleri ayrıca izlenir. [Yayın kontrol listesi](IAP_RELEASE_CHECKLIST.md)
