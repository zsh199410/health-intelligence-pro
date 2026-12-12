import copy
import csv
import hashlib
from pathlib import Path
import tempfile
import unittest
from validate_pulse_pairs import audit, PROTOCOL


class PulsePairValidationTests(unittest.TestCase):
    def dataset(self, root, participant="P01", index=1, error=2):
        # Deliberately synthetic fault-injection data, not device validation.
        def write(name, column, delta):
            path = root / name
            with path.open("w", newline="") as f:
                writer = csv.writer(f); writer.writerow(["seconds", column])
                for i in range(1201):
                    value = 0.7 + delta * (i % 100) / 100
                    writer.writerow([i / 100, value])
            return {"path": name, "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}
        start = 1800000000 + index * 100
        return {"trialID": "T" + str(index), "participantCode": participant, "phoneModel": "synthetic-phone",
                "osVersion": "test", "appCommit": "synthetic", "lightCondition": "test-light", "contactCondition": "test-contact",
                "referenceDevice": "synthetic-ecg", "referenceVoltageUnit": "mV", "referenceRateMethod": "synthetic-test",
                "clockMethod": "synthetic-clock", "qualityAlgorithmVersion": "synthetic-test", "hand": "left", "mode": "quick", "qualityPassed": True,
                "referenceReviewed": True, "clockSynchronized": True, "clockUncertaintySeconds": 0.05,
                "referenceClockOffsetSeconds": 0, "opticalStartUnixSeconds": start, "opticalEndUnixSeconds": start + 12,
                "referenceStartUnixSeconds": start, "referenceEndUnixSeconds": start + 12,
                "opticalRateBpm": 60 + error, "referenceRateBpm": 60,
                "opticalArtifact": write(f"optical-{index}.csv", "intensity", 0.001 * index),
                "referenceArtifact": write(f"reference-{index}.csv", "voltage", 0.002 * index)}

    def manifest(self, trials):
        return {"protocolID": PROTOCOL, "datasetKind": "synthetic", "trials": trials}

    def test_independent_pairs_bias_mae_and_sample_sd_limits(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            trials = [self.dataset(root, "P" + str(i), i, error) for i, error in enumerate([1, 2, 3], 1)]
            result = audit(self.manifest(trials), root)
            self.assertEqual(result["attempted"], 3)
            self.assertEqual(result["paired"], 3)
            self.assertEqual(result["descriptivePairStatistics"]["biasBpm"], 2)
            self.assertEqual(result["descriptivePairStatistics"]["maeBpm"], 2)
            self.assertAlmostEqual(result["agreementLimits"]["sampleSDBpm"], 1)
            self.assertAlmostEqual(result["agreementLimits"]["lowerBpm"], 0.04)
            self.assertEqual(result["datasetKind"], "synthetic")

    def test_repeated_participant_does_not_get_independent_limits(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            trials = [self.dataset(root, "P01", i) for i in range(1, 4)]
            result = audit(self.manifest(trials), root)
            self.assertEqual(result["paired"], 3)
            self.assertEqual(result["uniqueParticipants"], 1)
            self.assertFalse(result["agreementLimits"]["available"])

    def test_rejected_and_nonoverlapping_trials_remain_in_denominator(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            a = self.dataset(root, index=1); a["qualityPassed"] = False; a["opticalRateBpm"] = None
            b = self.dataset(root, index=2); b["referenceStartUnixSeconds"] += 100; b["referenceEndUnixSeconds"] += 100
            result = audit(self.manifest([a, b]), root)
            self.assertEqual(result["attempted"], 2)
            self.assertEqual(result["excluded"], 2)
            self.assertEqual(result["exclusionCounts"]["optical-quality-rejected"], 1)
            self.assertEqual(result["exclusionCounts"]["less-than-90pct-common-window"], 1)

    def test_hash_tampering_duplicate_ids_and_reused_artifacts_are_rejected(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d); a = self.dataset(root)
            b = copy.deepcopy(a); b["trialID"] = "other"
            result = audit(self.manifest([a, b]), root)
            self.assertEqual(result["paired"], 0)
            self.assertEqual(result["exclusionCounts"]["reused-acquisition-artifact"], 2)
            self.assertEqual(audit(self.manifest([a, a]), root)["exclusionCounts"]["missing-or-duplicate-trial-id"], 2)
            (root / a["opticalArtifact"]["path"]).write_text("corrupted")
            result = audit(self.manifest([a]), root)
            self.assertEqual(result["paired"], 0)
            self.assertIn("SHA256 mismatch", result["trials"][0]["detail"])

    def test_unreviewed_unsynchronized_nonfinite_and_outside_files_refused(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d); original = self.dataset(root)
            cases = [{"referenceReviewed": False}, {"clockSynchronized": False}, {"clockUncertaintySeconds": 0.11},
                     {"opticalRateBpm": float("nan")}, {"opticalArtifact": {"path": "../outside.csv", "sha256": "a"*64}}]
            for update in cases:
                trial = dict(original, **update)
                self.assertEqual(audit(self.manifest([trial]), root)["paired"], 0)

    def test_device_data_requires_explicit_deidentification_confirmation(self):
        with self.assertRaises(ValueError):
            audit({"protocolID": PROTOCOL, "datasetKind": "device", "trials": []}, Path("."))
        with self.assertRaises(ValueError):
            audit({"protocolID": PROTOCOL, "trials": []}, Path("."))


if __name__ == "__main__":
    unittest.main()
