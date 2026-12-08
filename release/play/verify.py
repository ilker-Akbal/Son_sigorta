"""WSGI purchase verifier. No caller-supplied SKU, grant amount or purchase state is accepted."""
from contextlib import closing
import hashlib
import hmac
import json
from pathlib import Path
import re
import sqlite3
from urllib.parse import quote
from uuid import UUID


PRODUCTS = json.loads((Path(__file__).resolve().parents[2] / "data/iap_products.json").read_text(encoding="utf-8"))
PACKAGE = "com.sonsigorta.game"
SCOPE = "https://www.googleapis.com/auth/androidpublisher"


class Rejected(ValueError):
    pass


def google_lookup(token):
    from google.auth import default
    from google.auth.transport.requests import AuthorizedSession

    credentials, _ = default(scopes=[SCOPE])
    url = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PACKAGE}/purchases/productsv2/tokens/"
    with AuthorizedSession(credentials) as http:
        response = http.get(url + quote(token, safe=""), timeout=8, allow_redirects=False)
        if response.status_code in (400, 404, 410):
            raise Rejected()
        if response.status_code != 200:
            raise RuntimeError("Publisher service unavailable")
        return response.json()


class Verifier:
    def __init__(self, database, lookup=google_lookup):
        self.database = database
        self.lookup = lookup
        with closing(sqlite3.connect(database)) as db:
            db.execute("""CREATE TABLE IF NOT EXISTS claims (
                digest TEXT PRIMARY KEY, sku TEXT NOT NULL, binding TEXT NOT NULL,
                revoked INTEGER NOT NULL DEFAULT 0)""")
            db.commit()

    def verify(self, token, installation):
        if not isinstance(token, str) or not 1 <= len(token) <= 2048 or not token.isascii() or not token.isprintable():
            raise Rejected()
        if not isinstance(installation, str) or not re.fullmatch(r"(?:[a-f0-9]{64})?", installation):
            raise Rejected()
        purchase = self.lookup(token)
        # The RC2 verifier accepts only Google license-test purchases.
        if not isinstance(purchase, dict) or not isinstance(purchase.get("testPurchaseContext"), dict):
            raise Rejected()
        items = purchase.get("productLineItem")
        if not isinstance(items, list) or len(items) != 1 or not isinstance(items[0], dict):
            raise Rejected()
        item = items[0]
        sku = item.get("productId")
        if sku not in PRODUCTS:
            raise Rejected()
        digest = hashlib.sha256(token.encode()).hexdigest()
        result = {"digest": digest, "sku": sku, "intent": "", "state": "pending"}
        status = purchase.get("purchaseStateContext", {}).get("purchaseState")
        if status == "PENDING":
            return result
        offer = item.get("productOfferDetails", {})
        if status not in ("PURCHASED", "CANCELLED") or type(offer.get("quantity")) is not int or offer["quantity"] != 1:
            raise Rejected()
        revoked = status == "CANCELLED" or offer.get("refundableQuantity") == 0
        if not revoked and offer.get("refundableQuantity") != 1:
            raise Rejected()
        consumption = offer.get("consumptionState")
        if not revoked and consumption not in ("CONSUMPTION_STATE_YET_TO_BE_CONSUMED", "CONSUMPTION_STATE_CONSUMED"):
            raise Rejected()
        consumed = consumption == "CONSUMPTION_STATE_CONSUMED"
        binding = ""
        if PRODUCTS[sku]["type"] == "consumable":
            owner = purchase.get("obfuscatedExternalAccountId", "")
            nonce = purchase.get("obfuscatedExternalProfileId", "")
            if not owner or not hmac.compare_digest(installation, owner):
                raise Rejected()
            try:
                result["intent"] = str(UUID(nonce))
            except (ValueError, TypeError, AttributeError):
                raise Rejected() from None
            binding = hashlib.sha256((owner + "/" + result["intent"]).encode()).hexdigest()
        elif consumed:
            raise Rejected()
        else:
            result["intent"] = purchase.get("obfuscatedExternalProfileId", "")
        # A refund is terminal even if an older in-flight lookup arrives afterwards.
        with closing(sqlite3.connect(self.database, timeout=5)) as db, db:
            db.execute("INSERT OR IGNORE INTO claims VALUES (?, ?, ?, ?)", (digest, sku, binding, revoked))
            old_sku, old_binding, old_revoked = db.execute(
                "SELECT sku,binding,revoked FROM claims WHERE digest=?", (digest,)).fetchone()
            if (old_sku, old_binding) != (sku, binding):
                raise Rejected()
            if revoked:
                db.execute("UPDATE claims SET revoked=1 WHERE digest=?", (digest,))
            result["state"] = "revoked" if revoked or old_revoked else ("settled" if consumed else "purchased")
        return result

    def __call__(self, environ, start_response):
        status, body = "400 Bad Request", {}
        try:
            length = int(environ.get("CONTENT_LENGTH") or 0)
            if (environ["REQUEST_METHOD"] != "POST" or environ.get("PATH_INFO") != "/verify"
                    or environ.get("CONTENT_TYPE", "").split(";")[0] != "application/json" or not 0 < length <= 4096):
                raise Rejected()
            data = json.loads(environ["wsgi.input"].read(length))
            if not isinstance(data, dict) or set(data) != {"token", "installation"}:
                raise Rejected()
            body = self.verify(data["token"], data["installation"])
            status = "200 OK"
        except ValueError:
            pass
        except Exception:
            # Transport exceptions can contain Google's token-bearing URL. Never log or return them.
            status = "503 Service Unavailable"
        start_response(status, [("Content-Type", "application/json"), ("Cache-Control", "no-store")])
        return [json.dumps(body).encode()]


if __name__ == "__main__":
    import argparse
    from wsgiref.simple_server import WSGIRequestHandler, make_server

    class NoAccessLog(WSGIRequestHandler):
        def log_message(self, format, *args):
            pass

    parser = argparse.ArgumentParser(description="Run the license-test verifier on loopback.")
    parser.add_argument("database", type=Path)
    parser.add_argument("--port", type=int, default=8080)
    args = parser.parse_args()
    with make_server("127.0.0.1", args.port, Verifier(args.database), handler_class=NoAccessLog) as server:
        server.serve_forever()
