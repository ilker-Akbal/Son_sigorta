# Son Sigorta · Faz 3 teslimi

Godot 4.7.2, GDScript · 4 Aralık 2026

## Kampanya rotası

1. Çınar’da bobin ve hazırlık tezgâhıyla **Akşam sözleşmesi**ni tamamla. İlk devir Pazar Yeri’ni açar.
2. Pazar’ın yoğun saatini bataryayla, **Belediye sözleşmesi**ni iki hat düzeniyle tamamla. İkinci devir İskele’yi açar.
3. İskele’de kişisel trafonla soğuk zincir yüklemesini bitir. Bildiğin batarya planıyla yerel bataryayı kurup **Son Feribot**ta feribotla birlikte vinç işini veya buz ikmalini besle. Üçüncü devir Sanayi Bölgesi’ni açar.
4. Sanayi’deki ilk siparişten sonra Vardiya Panosu planını öğren, pano ve şebeke ekipmanını kur. Üretim denemesini tamamlayıp **Çift Vardiya**ya gir. Final sonucu rozetle birlikte **Mahalle seç** ve **Sanayi’de devam et** eylemlerini açar. [Oynama ve çalıştırma talimatları](README.md)

## Eski APK’nın üzerine güncelleme

Çalışan Faz 2 APK’sı ve onunla normal ekranlardan üretilen iki bağımsız kayıt noktası `.local/phase3/legacy` altında saklandı. Paket kimliği `com.sonsigorta.game`, debug imza sertifikası aynı, sürüm kodu **2 → 3** ve uygulama sürümü **0.2.0 → 0.3.0**. [Faz 2 APK yedeği](.local/phase3/legacy/SonSigorta-Faz2-0.2.0.apk)

İzole Pixel 8’de `adb install -r` kullanıldı. Yüklemeden sonra ilk açılıştan önce eski yuvaların baytları değişmemişti. İlk açılış sürüm 3 kaydı üretti. İkinci açılışta kayıt sırası ve ödüller aynı kaldı.

| Faz 2 kaydı | Faz 3’te gözlenen |
| --- | --- |
| İskele yüklemesi sürüyor · 7. saniye, 1/4 ortak besleme, 50 kasa, kişisel trafo ve 5 prestij | Aynı noktadan sürdü. Yükleme **560** bir kez ödedi ve kasa **610** oldu. |
| İskele yüklemesi ödenmiş · 610 kasa, 5 toplam prestij, kişisel trafo | **Son Feribot** doğrudan açıldı. Kasa 610 kaldı. |

Her iki kayıtta Çınar ve Pazar finalleri tanındı. İskele yüklemesi tek başına kampanya rozeti vermedi. [Eski aktif vardiyanın ödemesi](.local/phase3/evidence/upgraded-pier-lift-paid-once.png) · [Ödenmiş kayıtta Son Feribot](.local/phase3/evidence/pier-completed-last-ferry-unlocked.png)

## Son Feribot ve üçüncü devir

Temel besleme 12 saniye boyunca A’da **2**, B’de **4** güç tuttu. Vinç **0–4. saniye**, buz **4–8. saniye**, feribot **8–12. saniye** aralığındaydı. Batarya için Pazar’dan öğrenilen plan kullanıldı. Fiziksel kurulum **200** para tuttu.

| 24 E ile seçilen rota | Tahmini ek enerji | Gözlenen |
| --- | --- | --- |
| Vinç ve feribot | 24 E | Simülasyonda 24 E tüketildi, **0 E** kaldı, **980** ödendi. |
| Buz ikmali ve feribot | 20 E | Simülasyonda ve Android’de 20 E tüketildi, **4 E** kaldı, **875** ödendi. |
| İki yan iş ve feribot | 32 E | Simülasyonda 23 E tüketildi ve kullanılamayan **1 E** kaldı. Temel hizmetler sürdü. Feribotun gerektirdiği 3 ek güce ulaşılamadı ve ödeme **0** oldu. |

Android’de buz seçimi ve **24 E** planlama molasında kapatıp açınca korundu. Aktif vardiya **7. saniye, buz 3/4, 18 E** ile kapatıldı ve aynı noktadan devam etti. [Türkçe teklifler](.local/phase3/evidence/ferry-03-offers-tr-16x9.png) · [İngilizce teklifler](.local/phase3/evidence/ferry-05-offers-en-16x9.png) · [Feribot sonucu](.local/phase3/evidence/ferry-07-ice-success.png)

Devir önizlemesi iptal edildiğinde **1.285 kasa, 5 toplam ve 0 harcanabilir prestij** aynı kaldı. Art arda iki onay bir kez **+4** verdi. Sanayi **0 kasa, 9 toplam, 4 harcanabilir ve ×5,50** ile açıldı. Dil, batarya ve trafo planları ile üç final kaydı taşındı. [Üçüncü devir](.local/phase3/evidence/transfer-02-third-preview-en.png)

## Vardiya Panosu ve Çift Vardiya

Android’de ilk Sanayi siparişi **100 × 5,50 = 550** ödedi. Pano planı **4 prestij** tuttu. Alımdan sonra **9 toplam, 0 harcanabilir, ×5,50** ve **550 kasa** korundu. Fiziksel pano **50**, trafo **300** ve batarya **200** tuttu. Üç kurulumdan sonra kasa **0** oldu. Üretim denemesi batarya enerjisi harcamadan **440** ödedi. Çift Vardiya **1.100** ödedi ve kasayı **1.540**’a çıkardı. [İlk 550 ödeme](.local/phase3/evidence/industry-02-first-payment-550.png) · [İngilizce plan onayı](.local/phase3/evidence/industry-05-plan-four-prestige-en.png) · [Türkçe plan onayı](.local/phase3/evidence/industry-07-plan-four-prestige-tr.png) · [Üç yerel kurulum](.local/phase3/evidence/industry-12-all-equipment-installed-tr.png)

| Plan | Önizleme | Ölçülen sonuç |
| --- | --- | --- |
| 0 / 0 | Tepe 9 güç, teslim 4 sn, 12 E | Windows ve simülasyonda **4 sn, 12 E**, 24 E’den 12 E kaldı. |
| 0 / 2 | Tepe 9 güç, teslim 6 sn, 6 E | Android ve simülasyonda **6 sn, 6 E**, 24 E’den 18 E kaldı. |
| 0 / 4 | Tepe 6 güç, tahmini teslim 8 sn, 0 E | Simülasyonda 6. saniyede son teslim kaçtı ve ödeme 0 oldu. |

Simülasyonda bir makinenin şalteri kesilince kesintisiz çalışma sayacı sıfırlandı. Sonraki üç saniyelik çalışma dört saniye koşulunu tamamlamadı. Başarılı sonucun enerji ölçümü, iş bittikten sonraki şarjla değişmedi. Android’de kısa dikey ekranda Türkçe ve İngilizce zaman çizelgeleri ve 0/4 planının son teslim uyarısı görüntülendi. Canlı vardiyada iki makine birlikte çalışırken A **5/5**, B **4/4**, üretim **6 + 3** güçtü. [Windows 0/0 planı](.local/phase3/evidence/windows-04-fast-plan.png) · [Türkçe 0/2 planı](.local/phase3/evidence/industry-16-double-shift-0-2-tr-16x9.png) · [İngilizce 0/2 planı](.local/phase3/evidence/industry-18-double-shift-0-2-en-16x9.png) · [0/4 uyarısı](.local/phase3/evidence/industry-17-double-shift-missed-deadline-tr-16x9.png) · [Canlı üretim](.local/phase3/evidence/industry-19-double-shift-live-en.png) · [Android’de 6 sn, 6 E ve rozet](.local/phase3/evidence/industry-20-campaign-badge-6s-6E-en.png)

## Rozet ve mahalle kayıtları

Temiz profille ana sahnenin normal düğmeleri kullanılarak dört final, üç devir, rozet, Pazar’da iki ek sipariş ve Sanayi’ye dönüş tamamlandı. Windows paketinde 0/0 planı fareyle uygulandı. Sonuçtan mahalle seçilerek Pazar’a dönüldü. Android’de sonuçtan açılan kampanya ekranı iki dilde de dört tamamlanmış finali gösterdi. [Temiz profil UI çıktısı](.local/phase3/evidence/clean-campaign-ui.log) · [Windows mahalle seçimi](.local/phase3/evidence/windows-06-district-selection.png) · [Türkçe kampanya](.local/phase3/evidence/campaign-02-four-districts-tr-16x9.png) · [İngilizce kampanya](.local/phase3/evidence/campaign-01-four-districts-en-16x9.png)

Eski sürümden geldiği için arşivi bulunmayan bitmiş bir mahallenin ilk ziyaretinde oynanabilir yerel ekipman ve **0 kasa** açılır. Sonraki ziyaretler mahallenin arşivini yükler. Var olan mahalle arşivlerinin kasası, ekipmanı ve hatları ayrı saklanır.

Android’de Pazar’ın ilk serbest ziyaretinde kasa **0** idi. Aynı ek ekmek siparişi iki ayrı vardiyada **550 + 550** ödedi. İlk makbuz tekrar açıldığında kasa **550** kaldı. İkinci makbuz iki kez açılıp kapatıldı ve kasa **1.100** kaldı. Profilde **9 toplam, 0 harcanabilir prestij**, dört tamamlanmış final ve tek Şebeke Ustası rozeti korundu. [İlk sipariş](.local/phase3/evidence/campaign-05-bread-first-receipt-550-tr.png) · [İkinci sipariş](.local/phase3/evidence/campaign-08-bread-second-receipt-1100-tr.png) · [İkinci makbuz yeniden açık](.local/phase3/evidence/campaign-09-bread-second-reopened-1100-tr.png)

Sanayi’ye dönüldüğünde **1.540 kasa, 18 E**, kişisel trafo, yerel Vardiya Panosu, şalterler ve hat atamaları Pazar’a gitmeden önceki kayıtla bire bir eşleşti. Uygulamayı kapatıp **Devam Et** ile açmak aynı kaydı geri getirdi. Pazar’ın **1.100** parası kendi arşivinde kaldı. [Sanayi’ye dönüş](.local/phase3/evidence/campaign-11-industry-returned-tr.png) · [Soğuk açılıştan sonra Sanayi](.local/phase3/evidence/campaign-12-industry-reopened-tr.png)

## Paketler ve doğrulama kapsamı

| Paket | Kesin yol | Kullanılan doğrulama |
| --- | --- | --- |
| Windows x64 | `C:\Dev\Son_sigorta\build\windows\SonSigorta.exe` | İzole masaüstünde fareyle Vardiya Panosu, final ve serbest mahalle seçimi. |
| Android debug · arm64 ve x86_64 | `C:\Dev\Son_sigorta\build\android\SonSigorta-debug.apk` | İmzalı 0.3.0 (kod 3). Pixel 8 API 36 x86_64 üzerinde yerinde güncelleme, 1080 × 1920’de iki dil ve Feribot’tan serbest dönüşe kadar dokunmatik oynama. |

Faz 1 ve Faz 2 regresyonları çalıştı. Faz 3 simülasyonu gerçek V2 yuvalarıyla kayıt yükseltmesini, kesilen devir yazımında geri almayı, final bütçelerini ve mahalle kayıt ayrımını sınadı. [Faz 1 regresyonu](.local/phase3/evidence/phase1-regression.log) · [Faz 2 regresyonu](.local/phase3/evidence/phase2-regression.log) · [Faz 3 simülasyonu](.local/phase3/evidence/phase3-simulation.log)

Bu teslimde fiziksel Android cihaz ve iOS/macOS doğrulaması yapılmadı. [Yol haritası](ROADMAP.md)
