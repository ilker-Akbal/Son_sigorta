"""Generate an Xcode-only StoreKit configuration from the five canonical SKUs."""
import json
from pathlib import Path
import sys
from uuid import NAMESPACE_URL, uuid5


def fixture(catalog):
    # Test data only. The exported game always gets its label from Product.displayPrice.
    approved = json.loads((Path(__file__).resolve().parents[1] / "apple_prices.json").read_text())
    if approved.keys() != catalog.keys():
        raise ValueError("Expected the five Son Sigorta product IDs")
    products = []
    for sku, item in catalog.items():
        products.append({
            "internalID": str(uuid5(NAMESPACE_URL, sku)),
            "productID": sku, "referenceName": item["en"][0], "familyShareable": False,
            "displayPrice": approved[sku],
            "type": "Consumable" if item["type"] == "consumable" else "NonConsumable",
            "localizations": [{"locale": "en_US", "displayName": item["en"][0], "description": item["en"][1]},
                              {"locale": "tr", "displayName": item["tr"][0], "description": item["tr"][1]}],
        })
    return {"identifier": str(uuid5(NAMESPACE_URL, "com.sonsigorta.game/test")), "products": products,
            "settings": {"_locale": "tr_TR", "_storefront": "TUR"}, "nonRenewingSubscriptions": [],
            "subscriptionGroups": [], "version": {"major": 3, "minor": 0}}


if __name__ == "__main__":
    source, destination = map(Path, sys.argv[1:])
    destination.write_text(json.dumps(fixture(json.loads(source.read_text(encoding="utf-8")))), encoding="utf-8")
