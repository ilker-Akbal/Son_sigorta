"""Regenerate or check the copyable store matrix against the runtime catalogue."""
import argparse
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "data/iap_products.json"
DOCUMENT = ROOT / "IAP_PRODUCT_CATALOG.md"


def render():
    lines = [
        "# Son Sigorta RC2 mağaza kataloğu", "",
        "Uygulama kimliği iOS ve Android için `com.sonsigorta.game`, App Store Connect uygulama numarası "
        "`6843757817`. Beş Product ID her iki mağazada aynıdır. Her satır ayrı bir fiyat kararı ve inceleme "
        "görseli bekliyor. Oyun ve bu matris aynı katalogu okur. [Kanonik katalog](data/iap_products.json)", "",
        "| Product ID | Apple türü | Google Play türü | TR ad | EN ad | TR açıklama | EN açıklama | Gerçek yerelleştirilmiş fiyat | IAP inceleme görseli |",
        "| --- | --- | --- | --- | --- | --- | --- | --- | --- |",
    ]
    for sku, item in json.loads(CATALOG.read_text(encoding="utf-8")).items():
        consumable = item["type"] == "consumable"
        fields = [f"`{sku}`", "Consumable" if consumable else "Non-consumable",
                  "One-time · tüketilir" if consumable else "One-time · kalıcı",
                  item["tr"][0], item["en"][0], item["tr"][1], item["en"][1],
                  f"Bekleniyor (`{item['price']}`)", "Bekleniyor"]
        lines.append("| " + " | ".join(fields) + " |")
    lines += ["", "Mağazada tek adetlik satın alma seçeneği kullanılır. Kasa paketleri ilk mahalle devrinden "
              "sonra açılır. Temalar görseldir. Atölye ve kampanya ödülleri oyun ekonomisine aittir.",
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
