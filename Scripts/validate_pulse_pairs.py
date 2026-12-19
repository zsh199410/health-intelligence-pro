#!/usr/bin/env python3
"""Offline, local-only PPG/ECG window agreement audit (not medical certification).

Usage: python3 Scripts/validate_pulse_pairs.py manifest.json --output review.json
All attempted trials remain in the denominator and receive an exclusion reason.
Reference mean rates must be reviewed externally; no ECG fiducials are invented.
"""
import argparse
from collections import Counter, defaultdict
import csv
import hashlib
import json
import math
from pathlib import Path
import re
import statistics

PROTOCOL = "ppg-ecg-window-audit-1"


def number(value):
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value):
        raise ValueError("non-finite or non-numeric value")
    return value


def artifact(root, specification, column):
    relative = Path(specification["path"])
    path = (root / relative).resolve()
    if relative.is_absolute() or not path.is_relative_to(root.resolve()) or not path.is_file():
        raise ValueError("artifact must be a local file inside the dataset")
    digest = specification["sha256"]
    if not isinstance(digest, str) or re.fullmatch(r"[a-f0-9]{64}", digest) is None:
        raise ValueError("missing SHA256")
    # Avoid loading an arbitrary large file into memory.
    if path.stat().st_size > 10_000_000:
        raise ValueError("artifact exceeds 10MB research limit")
    if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        raise ValueError("artifact SHA256 mismatch")
    with path.open(newline="") as stream:
        rows = list(csv.DictReader(stream))
    if not 2 <= len(rows) <= 200_000:
        raise ValueError("invalid sample count")
    times = [float(row["seconds"]) for row in rows]
    values = [float(row[column]) for row in rows]
    if times[0] != 0 or not all(math.isfinite(t) and t >= 0 for t in times) or not all(math.isfinite(v) for v in values):
        raise ValueError("invalid actual sample values")
    gaps = [b - a for a, b in zip(times, times[1:])]
    if min(gaps) <= 0:
        raise ValueError("timestamps must increase strictly")
    if column == "intensity" and (len(rows) > 4096 or not all(0 <= v <= 1 for v in values)):
        raise ValueError("invalid archived optical samples")
    return {"sha256": digest, "points": len(rows), "durationSeconds": times[-1],
            "sampleRateHz": (len(rows) - 1) / times[-1], "maximumGapSeconds": max(gaps)}


def trial_result(trial, root):
    participant = trial.get("participantCode", "")
    if re.fullmatch(r"[A-Za-z0-9_-]{1,64}", participant) is None:
        raise ValueError("use a pseudonymous participant code, no personal identifiers")
    for key in ["phoneModel", "osVersion", "appCommit", "lightCondition", "contactCondition", "referenceDevice", "referenceVoltageUnit", "referenceRateMethod", "clockMethod", "qualityAlgorithmVersion"]:
        if not isinstance(trial.get(key), str) or not trial[key].strip():
            raise ValueError("missing context: " + key)
    if trial.get("hand") not in ["left", "right"] or trial.get("mode") not in ["quick", "precision-round"]:
        raise ValueError("explicit hand and mode required")
    if trial.get("qualityPassed") is not True:
        return {"status": "excluded", "reason": "optical-quality-rejected", "detail": str(trial.get("rejectionReason", "not supplied"))[:300]}
    if trial.get("referenceReviewed") is not True:
        return {"status": "excluded", "reason": "reference-not-reviewed"}
    if trial.get("clockSynchronized") is not True:
        return {"status": "excluded", "reason": "clock-not-synchronized"}
    uncertainty = number(trial["clockUncertaintySeconds"])
    if not 0 <= uncertainty <= 0.1:
        return {"status": "excluded", "reason": "clock-uncertainty-over-100ms"}
    optical = artifact(root, trial["opticalArtifact"], "intensity")
    reference = artifact(root, trial["referenceArtifact"], "voltage")
    a, b = number(trial["opticalStartUnixSeconds"]), number(trial["opticalEndUnixSeconds"])
    # The declared offset maps the ECG clock onto the phone clock. It is
    # measured independently, never optimized to maximize agreement.
    offset = number(trial["referenceClockOffsetSeconds"])
    c = number(trial["referenceStartUnixSeconds"]) + offset
    d = number(trial["referenceEndUnixSeconds"]) + offset
    if b <= a or d <= c or min(b - a, d - c) < 8:
        raise ValueError("invalid or short analysis windows")
    if abs(optical["durationSeconds"] - (b - a)) > 0.01 or abs(reference["durationSeconds"] - (d - c)) > 0.01:
        raise ValueError("artifact duration differs from declared window")
    # Conservative guaranteed overlap under the independently measured clock
    # uncertainty. These are protocol rules, not clinical accuracy thresholds.
    overlap = max(0, min(b, d) - max(a, c) - uncertainty)
    fraction = min(overlap / (b - a), overlap / (d - c))
    if fraction < 0.9:
        return {"status": "excluded", "reason": "less-than-90pct-common-window", "commonWindowFraction": fraction}
    ppg, ecg = number(trial["opticalRateBpm"]), number(trial["referenceRateBpm"])
    if not 40 <= ppg <= 180 or ecg <= 0:
        raise ValueError("invalid rate or outside current optical estimator range")
    return {"status": "paired", "errorBpm": ppg - ecg, "meanRateBpm": (ppg + ecg) / 2,
            "participantCode": participant, "phoneModel": trial["phoneModel"], "osVersion": trial["osVersion"],
            "appCommit": trial["appCommit"], "lightCondition": trial["lightCondition"], "contactCondition": trial["contactCondition"],
            "hand": trial["hand"], "mode": trial["mode"], "commonWindowFraction": fraction,
            "opticalRateBpm": ppg, "referenceRateBpm": ecg, "opticalWindowUnixSeconds": [a, b], "correctedReferenceWindowUnixSeconds": [c, d],
            "clockUncertaintySeconds": uncertainty, "referenceClockOffsetSeconds": offset,
            "referenceVoltageUnit": trial["referenceVoltageUnit"], "referenceRateMethod": trial["referenceRateMethod"],
            "clockMethod": trial["clockMethod"], "qualityAlgorithmVersion": trial["qualityAlgorithmVersion"],
            "optical": optical, "reference": reference}


def describe(errors):
    return {"pairs": len(errors), "biasBpm": statistics.mean(errors),
            "maeBpm": statistics.mean(abs(x) for x in errors), "rmseBpm": math.sqrt(statistics.mean(x*x for x in errors))}


def audit(manifest, root):
    if manifest.get("protocolID") != PROTOCOL or manifest.get("datasetKind") not in ["synthetic", "device"]:
        raise ValueError("explicit protocolID and datasetKind (synthetic/device) required")
    if manifest["datasetKind"] == "device" and manifest.get("localConsentAndDeidentificationConfirmed") is not True:
        raise ValueError("confirm local consent and deidentification for device data")
    trials = manifest["trials"]
    if not isinstance(trials, list) or len(trials) > 10000:
        raise ValueError("invalid trials")
    if any(not isinstance(t, dict) for t in trials):
        raise ValueError("each attempted trial must be an object")
    ids = Counter(str(t.get("trialID", "")) for t in trials)
    output = []
    for trial in trials:
        identity = str(trial.get("trialID", ""))
        if not identity or ids[identity] > 1:
            result = {"status": "excluded", "reason": "missing-or-duplicate-trial-id"}
        else:
            try:
                if manifest["datasetKind"] == "device" and re.fullmatch(r"[a-f0-9]{40}", str(trial.get("appCommit", ""))) is None:
                    raise ValueError("device trials require the exact 40-character source commit")
                result = trial_result(trial, root)
            except (ValueError, KeyError, OSError, TypeError, csv.Error) as error:
                result = {"status": "excluded", "reason": "invalid-input", "detail": str(error)}
        output.append(dict(trialID=identity, **result))
    # Reuse of either acquisition in two supposedly independent pairs is
    # ambiguous. Retain both attempts, exclude both rather than keep a favorite.
    reused = {}
    for key in ["optical", "reference"]:
        hashes = Counter(t[key]["sha256"] for t in output if t["status"] == "paired")
        reused[key] = {h for h, count in hashes.items() if count > 1}
    for trial in output:
        if trial["status"] == "paired" and any(trial[key]["sha256"] in reused[key] for key in reused):
            trial.update(status="excluded", reason="reused-acquisition-artifact")
    pairs = [x for x in output if x["status"] == "paired"]
    summary = describe([p["errorBpm"] for p in pairs]) if pairs else None
    participants = Counter(p["participantCode"] for p in pairs)
    subject_errors = defaultdict(list)
    for pair in pairs:
        subject_errors[pair["participantCode"]].append(pair["errorBpm"])
    subject_means = {key: statistics.mean(values) for key, values in subject_errors.items()}
    limits = {"available": False, "reason": "need-at-least-3-independent-participants-and-one-pair-each"}
    if len(pairs) >= 3 and all(n == 1 for n in participants.values()):
        errors = [p["errorBpm"] for p in pairs]
        sd, mean = statistics.stdev(errors), statistics.mean(errors)
        limits = {"available": True, "sampleSDBpm": sd, "lowerBpm": mean - 1.96*sd, "upperBpm": mean + 1.96*sd,
                  "boundary": "Exploratory normal-error limits only; no confidence intervals or clinical pass/fail."}
    strata = {}
    for key in ["phoneModel", "osVersion", "appCommit", "lightCondition", "contactCondition", "hand", "mode"]:
        groups = defaultdict(list)
        for pair in pairs:
            groups[pair[key]].append(pair["errorBpm"])
        strata[key] = {label: describe(errors) for label, errors in groups.items()}
    return {"protocolID": PROTOCOL, "datasetKind": manifest["datasetKind"], "attempted": len(trials), "paired": len(pairs),
            "excluded": len(trials) - len(pairs), "exclusionCounts": dict(Counter(t["reason"] for t in output if t["status"] != "paired")),
            "uniqueParticipants": len(participants), "descriptivePairStatistics": summary,
            "participantMeanErrorsBpm": subject_means, "agreementLimits": limits,
            "strata": strata, "trials": output,
            "boundary": "Local audit of externally reviewed mean ECG rates, not beat pairs, clinical HRV, notch validation or medical certification. Optical quality flags are declared pipeline results, not independently re-estimated here. Synthetic data never validate device accuracy."}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("manifest", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    report = audit(json.loads(args.manifest.read_text()), args.manifest.resolve().parent)
    args.output.write_text(json.dumps(report, ensure_ascii=False, indent=2, allow_nan=False))
    print(f"{report['datasetKind']}: {report['attempted']} attempted; {report['paired']} paired; {report['excluded']} excluded. No clinical pass/fail.")
