"""Regenerate or check the copyable store matrix against the runtime catalogue."""
import argparse
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "data/iap_products.json"
DOCUMENT = ROOT / "IAP_PRODUCT_CATALOG.md"


def render():
    prices = json.loads((ROOT / "release/ios/apple_prices.json").read_text())
    lines = [
        "# Son Sigorta V3.2 mağaza kataloğu", "",
        "Uygulama kimliği iOS ve Android için `com.sonsigorta.game`, App Store Connect uygulama numarası "
        "`6843757817`. Her iki platform için aynı altı kimlik hedeflenir. Oyun fiyat etiketini cihazın mağazasından alır. "
        "Türkiye baz fiyatları yalnız yayın belgeleri ve Xcode’un yerel test verisi içindir. [Katalog](data/iap_products.json)", "",
        "| Product ID | Apple türü | Google Play türü | TR ad | EN ad | TR açıklama | EN açıklama | Apple Türkiye baz fiyatı | Apple inceleme görseli |",
        "| --- | --- | --- | --- | --- | --- | --- | --- | --- |",
    ]
    for sku, item in json.loads(CATALOG.read_text(encoding="utf-8")).items():
        consumable = item["type"] == "consumable"
        fields = [f"`{sku}`", "Consumable" if consumable else "Non-consumable",
                  "One-time · tüketilir" if consumable else "One-time · kalıcı",
                  item["tr"][0], item["en"][0], item["tr"][1], item["en"][1],
                  prices[sku].replace(".", ",") + " TL", "Yeni görsel gerekli" if item.get("benefit") else "RC2 geçmiş kaydı"]
        lines.append("| " + " | ".join(fields) + " |")
    lines += ["", "22 Aralık 2026’da Apple’da uygulama ve önceki beş ürün için 175 bölge, beş ürün için TR/EN metin eşleşmesi, "
              "Türkiye baz fiyatı ve inceleme görseli doğrulandı. Ürünlerin durumu `READY_TO_SUBMIT`. "
              "Google Play fiyatları ve dağıtımı ayrıca doğrulanmalıdır. [Apple kontrolü](https://github.com/ilker-Akbal/Son_sigorta/actions/runs/50918869032)",
              "", "Mağazada tek adetlik satın alma seçeneği kullanılır. Kasa paketleri idle ortak kasasına eklenir. "
              "Harcanmamış satın alınan bakiye devirde kalır. Temalar görseldir. Reklamları Kaldır isteğe bağlı videoları etkilemez.",
              "", "Product ID değişiklikleri satın alma defteri migrasyonu ve platformlararası regresyon testi gerektirir. "
              "Belgeyi yeniden üretmek için proje kökünde `python release/iap_catalog.py --write` çalıştır.", ""]
    return "\n".join(lines)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--write", action="store_true", help="replace the generated document")
    args = parser.parse_args()
    expected = render()
    if args.write:
        DOCUMENT.write_bytes(expected.encode("utf-8"))
    elif not DOCUMENT.exists() or DOCUMENT.read_text(encoding="utf-8") != expected:
        raise SystemExit("Catalogue matrix differs from data/iap_products.json")
