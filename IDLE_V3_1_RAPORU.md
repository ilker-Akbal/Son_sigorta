# Son Sigorta V3.1 · Prestij ve ekonomi

Godot 4.7.2, Windows, `feat/idle-rework`. Başlangıç kaynağı `9d5c31f01cbccc6eae01ba962f7ebd7cc68dce5a`. Yerel paket `build/idle-v3-1/windows/SonSigorta.exe` altında. Aşağıdaki süreler otomasyon ölçümleridir. İnsan oturumu ölçülmedi.

## Temiz profil ve devir

`tests/idle_pacing.gd` yeni bir kayıtta sıfır kasayla başladı. Önerilen işlemler tek tek oyun oturumundan satın alındı. Bekleyişler bir sonraki gerçek döngü ödemesine kadar ilerletildi. Her yatırım, plan alımı ve devir onayına 1 sanal saniye eklendi. Bu sürede üretim sürdü. Haritada gezinme, seçim ve düşünme süresi modellenmedi.

| Hedef | Üretim beklemesi | İşlem | Toplam |
|---|---:|---:|---:|
| Başlangıçtan ilk 3 puana | 494,614 sn | 89 | 583,614 sn |
| Başlangıçtan ilk devir onayı dahil | 494,614 sn | 90 | 584,614 sn |
| Devirden itibaren Çınar’ın altı bağlantısı | 30,407 sn | 14 | 44,407 sn |
| Devirden itibaren önceki gelir ve Pazar deposu birlikte | 60,373 sn | 35 | 95,373 sn |
| İlk devirden ikinci devir onayına | 74,498 sn | 41 | 115,498 sn |

Son üç satır aynı başlangıçtan ölçülmüştür. İlk işlem fırının kalıcı planını almaktır. Eski gelir 6.425.816/sn idi. Dönüşte 10. bina Pazar deposu yeniden bağlandığında toplam gelir 26.058.460/sn oldu. Çınar için 30–60 saniye, iki koşulun birlikte sağlanması için 60–120 saniye hedefi tutturuldu. Aday katsayılar ve mevcut öneri akışı korundu.

Üç puanın toplam üretim eşiği 462.341.326 olarak kaldı. V3’teki önceki rota ilk devir için 682,738 saniye ölçmüştü. O ölçüm ortalama gelirle bekleme tahmini kullanmıştı. V3.1 ölçümü döngü sınırlarında kasayı kontrol etti. Süre farkının tamamı tek bir katsayıya yüklenemez.

## Ekonomi

- Verilmiş toplam puan H ile otomatik kalıcı gelir `1 + 3H` olur. Planlar bunu ayrıca çarpar. Bekleyen ödül devredilene kadar etki etmez. Harcama H’yi azaltmaz.
- Ödeme süresi V3 süresinin `min(4, 1 + H)` değerine bölümüdür. En az 1 saniye sürer. Tam ödeme ortalama gelirle sürenin çarpımıdır. Hesap, milisaniyenin üçte birini ve kısmi döngü tutarını ayrı tutar.
- Seviyeler 50, 100, 200’de sırasıyla ek ×2, ×2, ×3 verir. 200 üstü gelir seviye başına %1,25 büyür. 400’den itibaren 200 seviyede bir ek ×2 aynı kesirli hesaba girer. Yalnız son temel gelir aşağı yuvarlanır. Çizim 200’de son aşamasına ulaşır.
- Normal fiyatlar, 200 sonrası %2 fiyat artışı, merkez bedeli `250 × 4^g` ve kapasitesi korunur. Kalıcı kapasite planı tek seferlik 34 puandır.
- Tek güncel puan hesabı `sim/idle_curves.gd` içindedir. `T(q) = ceil(462341326 × ((q+4)^4 − 256) / 2145)`. Tersi için uygun ömür boyu üretimden tam sayılı dördüncü kök alınır. Para ve puan eşikleri kayan noktayla karşılaştırılmaz. Eski V3 eğrisi yalnız geçmiş hakları doğrular.

### Plan fiyatları

`data/idle.json` içinde 0–23 arası `progression_order` kişisel fiyatı belirler. Bina başına tek seferlik ×2 bedeli `ceil(2 × (7/5)^i)` olur.

| Bölge | İşletmeler ve kişisel puanlar | Mahalle I → II |
|---|---|---|
| Çınar | Fırın 2, Apartman 3, Bakkal 4, Çay bahçesi 6, Küçük atölye 8, Tramvay durağı 11 | 43 → 86 |
| Pazar | Manav 16, Çiçekçi 22, Lokanta 30, Pazar deposu 42, Çarşı 58, Pazar meydanı 81 | 312 → 624 |
| İskele | Balıkçı 114, Buzhane 159, Liman ofisi 223, Yük deposu 312, Vinç 436, Feribot 610 | 2.318 → 4.636 |
| Sanayi | Tamirhane 854, Dokuma 1.196, Pres 1.674, Isıl fırın 2.343, Montaj 3.280, Büyük tesis 4.592 | 17.424 → 34.848 |

Kişisel planların toplamı 16.076 puan. Mahallelerin ilk fiyatı ilgili altılı toplamın %125’inin yukarı yuvarlanmasıyla belirlenir. Genel plan 20.097 → 40.194 → 80.388 puandır. Mahalle ve genel planların her alımı ilgili geliri ve yalnız kendi sonraki bedelini ikiye katlar.

- İlk +3 ile fırın veya apartman alınabilir. Fırından sonra 1 puan kalır. İkinci +3 sonrasında 4 puanla apartman veya bakkal alınabilir. İki durumda da geniş kapsamlı planlar bütçenin dışındadır.
- Yeterli puanlı ayrı profilde Büyük tesis ve Sanayi planları, işletme bağlı olmadan ve önceki planlar alınmadan satın alındı. Etki ilk bağlantıda görüldü.

## İleri şehir

Hazır ve izole bir şehirde 23 işletme 200, Büyük tesis 350. seviyedeydi. Kalıcı planlar oyun işlemleriyle alındı. Kapasite, ilk 23 kişisel plan, Çınar/Pazar/İskele I ve Genel I etkindi. Kasa 100.000.000.000.000.000.000, toplam gelir 706.945.257.893.035.395.494/sn, verilmiş puan 35.000, harcanabilir 712 ve bekleyen +200 idi.

| Aynı anlık durumdan hedef | Bedel ve açık | Bekleme |
|---|---|---:|
| Büyük tesis 350 → 400 | 6.956.752.810.989.989.281.074 para, kasadan sonra 6.856.752.810.989.989.281.074 eksik | 10 sn |
| Büyük tesis kişisel planı | 4.592 puan, cüzdana göre 3.880, bekleyen ödülle 3.680 eksik | Devirle karşılanabilmesi için 229 sn |
| Devir ve sonraki puan | +200 hemen alınabilir. Bir ek puan için 37.617.501.825.259.504.363 uygun üretim | 0 sn ve 1 sn |

Büyük tesis kişisel planı mevcut gelirin %86,52’sini, Sanayi ilk planı %99,89’unu, genel ikinci kademe %100’ünü ikiye katlayacak kapsamdadır. Bu yüzden özellikle bu şehirde 4.592 puanlık kişisel plan anlamlıdır. 17.424 puanlık Sanayi ve 40.194 puanlık genel planın sonraki bedelleri sırasıyla 34.848 ve 80.388 olur. Üç bekleme, arada alım veya devir yapılmadan aynı ortak üretimle gözlendi. Bu tek durum tüm ileri oyun süresini göstermez.

## Kayıt ve Windows kabulü

- Aktif V3 fırını eski dönemde 450 ödedi. Bekleyen 112,5 yeni dönemin 450 üretimiyle birleşip bir kez 562,5 verdi. Eski kuralla kazanılan 1 puan korundu.
- Önceki V2 hakları da bulunan planlı V3 profilinde 44 verilmiş, 21 kullanılabilir ve 109 bekleyen puan aynen taşındı. Eski dönem 7.200 ödedi. Eski yarım döngünün 3.600 tutarı, yeni yarının 212.800 üretimiyle bir kez ödendi. Kesintili yazma, yeniden açılış, planlar, makbuz, tema ve erişilebilirlik ayarları kontrol edildi. Önceki kayıtlar değişmedi.
- Godot kontrolleri 49→50, 199→200, 399→400, toplu 400→1000, 4/3 saniyelik döngü, tek devir, 64 bit üstü puanlar ve 71. genel kademe alımı dahil geçti. Verilen bağımsız matematik dosyasının 11 grubu beklenen JSON’u üretti.
- Windows EXE’si 450×800 pencerede otomatik fare girişleriyle çalıştırıldı. Başlangıç olarak temiz simülasyonun ilk devir öncesi kayıt kopyası kullanıldı. Üç ×10 alımla fırın 100’den 130’a geldi. Kamera, seçim ve düğme yerleri korundu. +3 devir sonrası ilk ödeme 20, kişisel planla tam ödeme 40 oldu. Yeniden açılışta 4 ödeme için +160 geldi. İzole profiller pakete eklenmedi.
- Görseller yerel `build/idle-v3-1/kanit/` klasöründedir. `milestone-400.png` hızlandırılmış Godot arayüz kontrolünden, diğerleri paketlenmiş Windows uygulamasındandır. Harita çizimleri ve mağaza ürünleri değişmedi. Eski görsel galeri, tüm kampanya, mobil ve dağıtım işleri çalıştırılmadı.
