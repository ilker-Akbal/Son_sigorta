# Son Sigorta varlık kaydı

| Varlık | Kaynak ve üretim |
| --- | --- |
| Uygulama simgesi `icon.png` | Faz 1’de Son Sigorta için çizilen özgün raster simge. |
| Mağaza simgesi `icon-store.png` | Özgün simgenin oyun zemin rengi üzerine yerleştirilmiş 1024 × 1024 opak türevi. Google Play için aynı görsel 512 × 512 olarak hazırlanır. |
| Dört mahalle minyatürü | Godot `CanvasItem` çizim komutlarıyla proje için çizildi. Bina ışıkları ve hat işaretleri simülasyonun besleme durumunu kullanır. [Mahalle çizimi](../ui/neighborhood_map.gd) |
| Mahalle ve İskele teklif simgeleri | Özgün çizgi simgeleri. Vinç, buz ve feribot işaretleri teklif ile sahnede aynı çizimi kullanır. [Simgeler](../ui/district_mark.gd) |
| `switch_on.wav`, `switch_off.wav`, `route.wav`, `capacity.wav`, `payment.wav`, `transfer.wav` | Godot projesi için 24 kHz, 16 bit mono PCM olarak sentezlendi. Açılış ve kapanışta karşı yönlü kısa tonlar, hat onayında üç nota, uyarıda uyumsuz iki ton, ödemede yükselen kısa arpej ve devirde daha uzun bir arpej kullanılır. |
| `cinar.wav`, `market.wav`, `pier.wav`, `industry.wav` | Proje için dört saniyelik döngüler halinde sentezlendi. Çınar’da hafif kuş benzeri tonlar, Pazar’da tramvay çanı, İskele’de düşük su hareketi, Sanayi’de sabit motor uğultusu kullanılır. |
| `heating.wav`, `motor.wav` | Proje için bir saniyelik döngüler halinde sentezlendi. Fırın ve hareketli ekipmanlar canlı beslemeye göre bu sesleri kullanır. |
| Arayüz yazı tipi | Godot ile gelen varsayılan yazı tipi. Dağıtılan Godot bileşenleri ve yazı tipleri için lisans metinleri platform paketlerinin yanındaki `GODOT_COPYRIGHT.txt` dosyasındadır. [Godot üçüncü taraf bildirimleri](https://github.com/godotengine/godot/blob/4.7.2-stable/COPYRIGHT.txt) |

Oyuna özgü görsel ve sesler Son Sigorta projesinde kullanılır. Ses üretiminde harici kayıt veya örnek paket kullanılmadı. [Sentez kaynak betiği](audio/synthesize.py)
