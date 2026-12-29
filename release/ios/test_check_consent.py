"""Negative and positive fixtures for the trace checker, without any SDK calls."""
import unittest

from check_consent import check


LAUNCH = [
    "session start", "UMP QA fresh reset", "UMP update request", "UMP QA geography EEA",
    "UMP update status=1 form=1", "UMP form request", "opened privacy",
    "UMP form closed status=3", "closed privacy", "UMP canRequestAds=1",
]
ATT = ["ATT request", "ATT settled denied"]
ADS = ["GMA start", "GMA initialized", "request offline", "request banner", "ready offline",
       "banner ready", "banner impression"]
SUCCESS = LAUNCH + ATT + ADS


class ConsentTraceTest(unittest.TestCase):
    def test_normal_and_preexisting_att_denial(self):
        check(SUCCESS)
        check(LAUNCH[:1] + ATT[1:] + LAUNCH[1:] + ADS)

    def test_missing_proof(self):
        for event in ("session start", "UMP QA fresh reset", "UMP QA geography EEA",
                      "UMP update status=1 form=1", "UMP form request", "UMP form closed status=3",
                      "UMP canRequestAds=1", "ATT settled denied", "GMA start", "GMA initialized",
                      "request banner", "banner impression"):
            with self.subTest(event=event), self.assertRaises(ValueError):
                check([line for line in SUCCESS if line != event])
        for trace in ([], ["listing capture without ad requests"], LAUNCH + ATT, SUCCESS * 2,
                      SUCCESS + ["GMA start"], SUCCESS + ["UMP form request"]):
            with self.assertRaises(ValueError):
                check(trace)

    def test_request_and_visibility_are_different(self):
        for result in ("failed privacy", "UMP form failed", "UMP form closed status=1"):
            with self.assertRaises(ValueError):
                check([result if x == "UMP form closed status=3" else x for x in SUCCESS])
        check(LAUNCH[:7] + ["UMP form failed", "UMP canRequestAds=0"] + LAUNCH[2:] + ATT + ADS)

    def test_recheck_before_each_request(self):
        for block in ("ATT settled pending", "ATT request", "ATT settled restricted", "ATT settled authorized",
                      "UMP canRequestAds=0", "UMP form failed", "UMP update request", "UMP options request"):
            for activity in ("request banner", "request interstitial", "ready offline", "banner ready"):
                with self.subTest(block=block, activity=activity), self.assertRaises(ValueError):
                    check(SUCCESS + [block, activity])

    def test_options_need_fresh_eligibility(self):
        options = SUCCESS + ["UMP options request", "UMP canRequestAds=1", "UMP options closed"]
        with self.assertRaises(ValueError):
            check(options + ["request offline"])
        check(options + ["UMP canRequestAds=1", "request offline"])

    def test_active_app_and_single_ump_request(self):
        with self.assertRaises(ValueError):
            check(SUCCESS + ["app inactive", "request banner"])
        check(SUCCESS + ["app inactive", "app active", "request banner"])
        with self.assertRaises(ValueError):
            check(LAUNCH[:6] + ["UMP update request"] + LAUNCH[4:] + ATT + ADS)

    def test_early_ads_and_no_raw_trace_in_errors(self):
        for index in (0, 5, 9, 10, 11, 12, 13):
            with self.subTest(index=index), self.assertRaises(ValueError) as failure:
                check(SUCCESS[:index] + ["request private-marker"] + SUCCESS[index:])
            self.assertNotIn("private-marker", str(failure.exception))


if __name__ == "__main__":
    unittest.main()
