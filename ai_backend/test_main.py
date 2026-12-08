import unittest
from main import analyze

class BaselineTests(unittest.TestCase):
    def test_water(self):
        self.assertEqual(analyze("Water pipeline leakage", "other")["predicted_category"], "water")
    def test_marathi(self):
        self.assertEqual(analyze("पाणी येत नाही", "other")["predicted_category"], "water")
    def test_hazard(self):
        self.assertEqual(analyze("Exposed live wire", "power")["predicted_severity"], 5)
    def test_no_fabricated_scores(self):
        result = analyze("Unknown issue", "other")
        self.assertIsNone(result["suspicious_score"])
        self.assertIsNone(result["duplicate_score"])
        self.assertTrue(result["requires_human_review"])

if __name__ == "__main__":
    unittest.main()
