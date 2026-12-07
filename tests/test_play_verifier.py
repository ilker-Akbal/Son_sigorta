from concurrent.futures import ThreadPoolExecutor
from io import BytesIO
import json
from pathlib import Path
import sqlite3
import tempfile
import unittest
from unittest.mock import Mock
from uuid import uuid4

from release.play.verify import PRODUCTS, Rejected, Verifier


class PlayVerifierTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.path = Path(self.directory.name) / "claims.db"
        self.installation = "a" * 64
        self.intent = str(uuid4())
        self.token = str(uuid4())
        self.offer = {"quantity": 1, "refundableQuantity": 1,
                      "consumptionState": "CONSUMPTION_STATE_YET_TO_BE_CONSUMED"}
        self.item = {"productId": next(iter(PRODUCTS)), "productOfferDetails": self.offer}
        self.record = {"testPurchaseContext": {}, "purchaseStateContext": {"purchaseState": "PURCHASED"},
                       "productLineItem": [self.item], "obfuscatedExternalAccountId": self.installation,
                       "obfuscatedExternalProfileId": self.intent}
        self.lookup = Mock(return_value=self.record)
        self.app = Verifier(self.path, self.lookup)

    def verify(self):
        return self.app.verify(self.token, self.installation)

    def post(self, data):
        stream = json.dumps(data).encode()
        env = {"PATH_INFO": "/verify", "REQUEST_METHOD": "POST", "CONTENT_TYPE": "application/json",
               "wsgi.input": BytesIO(stream), "CONTENT_LENGTH": str(len(stream))}
        status = Mock()
        body, = self.app(env, status)
        return status.call_args.args[0], json.loads(body)

    def test_concurrent_retries_and_restart(self):
        with ThreadPoolExecutor(4) as pool:
            receipts = list(pool.map(lambda _: self.verify(), range(8)))
        self.assertTrue(all(row == receipts[0] for row in receipts))
        self.assertEqual(receipts[0]["intent"], self.intent)
        self.assertEqual(receipts[0]["state"], "purchased")
        self.assertEqual(Verifier(self.path, self.lookup).verify(self.token, self.installation), receipts[0])
        with sqlite3.connect(self.path) as db:
            claims = db.execute("SELECT * FROM claims").fetchall()
        self.assertEqual(len(claims), 1)
        for private in (self.token, self.intent, self.installation):
            self.assertNotIn(private, str(claims))

    def test_store_controls_product_and_binding(self):
        self.verify()
        self.record["obfuscatedExternalProfileId"] = str(uuid4())
        with self.assertRaises(Rejected):
            self.verify()
        self.record["obfuscatedExternalProfileId"] = self.intent
        self.item["productId"] = "com.sonsigorta.game.cash750"
        with self.assertRaises(Rejected):
            self.verify()

    def test_refund_is_terminal(self):
        self.verify()
        self.record["purchaseStateContext"]["purchaseState"] = "CANCELLED"
        self.assertEqual(self.verify()["state"], "revoked")
        self.record["purchaseStateContext"]["purchaseState"] = "PURCHASED"
        self.assertEqual(self.verify()["state"], "revoked")

    def test_refunded_quantity_and_consumed_purchase(self):
        self.offer["consumptionState"] = "CONSUMPTION_STATE_CONSUMED"
        self.assertEqual(self.verify()["state"], "settled")
        self.offer["refundableQuantity"] = 0
        self.assertEqual(self.verify()["state"], "revoked")

    def test_theme_can_restore_on_new_installation(self):
        self.item["productId"] = "com.sonsigorta.game.theme_night"
        self.assertEqual(self.app.verify(self.token, "")["state"], "purchased")
        self.assertEqual(self.app.verify(self.token, "b" * 64)["sku"], self.item["productId"])

    def test_consumable_cannot_restore_on_new_installation(self):
        with self.assertRaises(Rejected):
            self.app.verify(self.token, "b" * 64)

    def test_pending_and_unknown_state(self):
        self.record["purchaseStateContext"]["purchaseState"] = "PENDING"
        self.assertEqual(self.verify()["state"], "pending")
        self.record["purchaseStateContext"]["purchaseState"] = "PURCHASE_STATE_UNSPECIFIED"
        with self.assertRaises(Rejected):
            self.verify()

    def test_unknown_consumption_state_is_not_a_new_credit(self):
        self.offer.pop("consumptionState")
        with self.assertRaises(Rejected):
            self.verify()

    def test_reject_unknown_product_quantity_or_live_payment(self):
        self.offer["quantity"] = 2
        with self.assertRaises(Rejected):
            self.verify()
        self.offer["quantity"] = 1
        self.item["productId"] = "unknown"
        with self.assertRaises(Rejected):
            self.verify()
        self.item["productId"] = next(iter(PRODUCTS))
        self.record.pop("testPurchaseContext")
        with self.assertRaises(Rejected):
            self.verify()

    def test_reject_product_id_from_client_without_lookup(self):
        result = self.post({"token": self.token, "installation": self.installation, "sku": self.item["productId"]})
        self.assertEqual(result, ("400 Bad Request", {}))
        self.lookup.assert_not_called()

    def test_unavailable_or_rejected_upstream_never_returns_token(self):
        self.lookup.side_effect = RuntimeError(self.token)
        self.assertEqual(self.post({"token": self.token, "installation": self.installation}), ("503 Service Unavailable", {}))
        self.lookup.side_effect = Rejected()
        self.assertEqual(self.post({"token": self.token, "installation": self.installation}), ("400 Bad Request", {}))


if __name__ == "__main__":
    unittest.main()
