# Son Sigorta · Faz 2 teslimi

Godot 4.7.2, GDScript · 4 Aralık 2026

## Oyuna gir

Windows paketini şu PowerShell komutuyla açabilirsin.

```powershell
& 'C:\Dev\Son_sigorta\build\windows\SonSigorta.exe'
```

1. Pazarın yoğun saati tamamlandıktan sonra bataryayı **24 E** doldur ve **Destek** moduna al. **Belediye sözleşmesi**ni aç.
2. İlk pencerede A’ya apartman ve fırını, B’ye tramvayı bağla. İkinci pencerede tramvayı A’ya, fırını B’ye al. Her düzeni **Uygula ve başlat** ile birlikte devreye al.
3. İkinci devri onayla. İskele’de liman ofisinin şalterini açıp ilk yük siparişinden **350 para** kazan. Atölyeden **3 prestije** trafo planını öğren ve **300 paraya** cihazı kur.
4. Haritada vince dokunup B’yi seç. Soğuk depo A’da kalsın. İkisinin şalterini açıp **Soğuk zincir yüklemesi**ni başlat. Sonuçtan İskele’ye dönüp devam edebilirsin. [Çalıştırma ve test komutları](README.md)

## Faz 1 APK’sından yerinde güncelleme

`com.sonsigorta.game` uygulama kimliği ve debug sertifikası eşleşti. Sürüm kodu **1 → 2**, uygulama sürümü **0.1.0 → 0.2.0** oldu. Orijinal APK ve eski APK ile oynanarak elde edilen iki bağımsız kayıt noktası proje içindeki `.local/phase2/legacy` dizininde saklanıyor. [Faz 1 APK yedeği](.local/phase2/legacy/SonSigorta-Faz1-0.1.0.apk)

İzole Pixel 8 kurulumlarında `adb install -r` ile güncelleme yapıldı. İlk açılıştan önce eski kayıt yuvalarının baytları eşleşti. İlk açılış bir sürüm 2 kaydı yazdı. İkinci açılışta kayıt sırası, bakiye ve ilerleme aynı kaldı.

| Eski kayıt | APK güncellemesinden sonra görülen |
| --- | --- |
| Vardiya sürüyor · 14. saniye, 18 E, 2/6 ortak besleme, Destek | Aynı durumdan devam edildi. Eski yoğun saat 6 E ile bitti ve **300** bir kez ödendi. |
| Vardiya ödenmiş · 300 kasa, 2 toplam prestij, 6 E | Kasa 300 kaldı ve belediye sözleşmesi doğrudan açıldı. |

[Eski vardiyanın tamamlanması](.local/phase2/evidence/upgraded-old-rush-paid.png) · [Ödenmiş kayıtta açılan sözleşme](.local/phase2/evidence/upgraded-market-completed-advanced-unlocked.png)

## Pazar Yeri’nde ölçülen dağıtım

| Pencere ve düzen | Apartman / fırın / tramvay talebi | A / B yükü | Oyunda görülen |
| --- | --- | --- | --- |
| İlk · apartman ve fırın A’da | 2 / 3 / 4 | 5/5 · 4/4 | 3 saniye boyunca 9 güç |
| İkinci · ilk düzen sürüyor | 2 / 4 / 3 | **6/5** · 3/4 | 5 güç. Fırın hat sınırı nedeniyle beslenmedi. Sözleşme 0 ödedi ve tekrar açıldı. |
| İkinci · apartman ve tramvay A’da | 2 / 4 / 3 | 5/5 · 4/4 | 3 saniye boyunca 9 güç |

Başarılı rotada jeneratör **36 E**, batarya **18 E** sağladı. **24 E → 6 E** ölçüldü. Belediye sözleşmesi **360 para** ödedi. Belediye trafosu B’yi açtı ve kişisel plan kazandırmadı. Boş batarya denemesinde A ve B kendi sınırları içindeyken plan ekranı güç açığını ayrıca gösterdi. [Yanlış ikinci pencere](.local/phase2/evidence/routing-06-window-two-wrong-live.png) · [Doğru ikinci pencere](.local/phase2/evidence/routing-10-window-two-correct-live.png) · [Enerji özeti](.local/phase2/evidence/routing-11-advanced-passed.png) · [Boş batarya uyarısı](.local/phase2/evidence/final-market-short-battery-empty.png)

Yeni vardiya ilk pencerede **1/3 saniye, 21 E** ve uygulanmış hatlarla kapatılıp açıldı. İkinci pencerenin planlama molasında **3 toplam saniye, 3/6 ortak besleme ve 15 E** kayda alındı. Bekleme ve yeniden açılış bu değerleri değiştirmedi. İkinci pencere, oyuncu düzeni uyguladığında başladı.

## İkinci devir ve İskele ekonomisi

| Adım | Beklenen ve gözlenen |
| --- | --- |
| Devir önizlemesinden vazgeç | **660 kasa, 2 toplam prestij, 0 harcanabilir puan.** Kayıt aynı kaldı. |
| İkinci devri onayla | **+3** bir kez işlendi. İskele **0 kasa, 5 toplam prestij, 3 harcanabilir puan ve ×3,50** ile açıldı. Art arda onay ve yeniden açılış durumu korudu. |
| İlk yük siparişi | **100 × 3,50 = 350** para ödedi. |
| Kalıcı trafo planı | 3 puan harcandı. **5 toplam, 0 harcanabilir ve ×3,50** kaldı. Kasa 350 ve B hattı kapalıydı. |
| Fiziksel trafo kurulumu | **300 para** harcandı. Kasa 50 oldu ve **4 güç** taşıyan B hattı açıldı. Kapatıp açınca sahiplik ve bakiye korundu. |
| Soğuk zincir yüklemesi | Soğuk depo A’da **3/5**, vinç B’de **3/4** çalıştı. 4 saniyelik ortak besleme **560 para** ödedi. Mahalle **610 kasa** ile yeniden açıldı. |

Tamamlanan Çınar ve Pazar kayıtları, batarya planı ve ayarlar taşındı. İskele başlangıcında Pazar’ın kurulu bataryası ve belediye trafosu yerel ekipman listesinde bulunmuyordu. [Türkçe devir](.local/phase2/evidence/transfer-01-preview-tr-16x9.png) · [İngilizce devir](.local/phase2/evidence/transfer-03-preview-en-16x9.png) · [350 ödeme](.local/phase2/evidence/pier-04-payment-350-en-16x9.png) · [Plan onayı](.local/phase2/evidence/pier-07-plan-confirm-en-16x9.png) · [Kurulum onayı](.local/phase2/evidence/pier-10-install-confirm-tr-16x9.png) · [Kişisel trafo çalışıyor](.local/phase2/evidence/pier-15-personal-transformer-live.png)

## Paketler ve doğrulama kapsamı

| Paket | Kesin yol | Çalıştırma |
| --- | --- | --- |
| Windows x64 | `C:\Dev\Son_sigorta\build\windows\SonSigorta.exe` | İzole Windows masaüstünde, fareyle iki dağılım uygulandı. Belediye sözleşmesi 360 ödedi ve 6 E kaldı. |
| Android debug · arm64 ve x86_64 | `C:\Dev\Son_sigorta\build\android\SonSigorta-debug.apk` | Sertifika doğrulandı. Pixel 8 API 36 x86_64 üzerinde eski APK güncellemeleri ve Pazar’dan liman işinin sonuna kadar dokunmatik akış çalıştı. |

Pixel 8’de 1080×2400 ve 1080×1920 dikey görünümler incelendi. Kısa ekranda Türkçe ve İngilizce hat yükleri, devir özeti ve satın alma onayları görüldü. [İngilizce hat yükleri](.local/phase2/evidence/transfer-02-feeders-en-16x9.png) · [Windows hat planı](.local/phase2/evidence/windows-05-window-two-preview.png) · [İskele sonucu](.local/phase2/evidence/pier-16-harbor-result-tr-16x9.png) · [Güncel pakette yeniden açılan İskele](.local/phase2/evidence/final-harbor-short-screen.png)

Faz 1 kontrolleri ve Faz 2 simülasyonu çalıştı. Simülasyonda gerçek eski yuvalar ayrıca dosyadan açıldı. Kayıt yazımı engellendiğinde plan alımı, fiziksel kurulum ve ikinci devir önceki bakiyeyi ve sahipliği korudu. Parayı önce belge tezgâhına harcayan oyuncu, ek yük siparişi alarak kuruluma ulaşabildi. [Faz 1 regresyonu](.local/phase2/evidence/phase1-regression.log) · [Faz 2 simülasyonu](.local/phase2/evidence/phase2-simulation.log)

Fiziksel Android ve macOS/Xcode doğrulaması bu teslimde yapılmadı. Faz 3, yükleme sonrası tekrar açılabilen İskele’den devam edecek. [Yol haritası](ROADMAP.md)
