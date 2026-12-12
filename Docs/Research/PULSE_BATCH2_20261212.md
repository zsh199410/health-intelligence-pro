# Pulse second batch — source, UI and evidence audit

Parent / Build49 candidate remains **b1405faabeae140ae13d6b80bfbb3830e704066b**.
This batch does not assign a build, alter capture algorithms or safety gates,
merge, sign, package an IPA, modify main or upload personal health reports.
Muse must package the first candidate by exact SHA, not the moving branch head.

## Official constitution audit: a substantive correction

Official directory:
https://std.samr.gov.cn/gb/search/gbDetailed?id=473EBB99D729455EE06397BE0A0ABB9A

Official full-text viewer:
https://openstd.samr.gov.cn/bzgk/std/showGb?type=online&hcno=827D6D266BA52A2983F93638DA871028&request_locale=zh_CN

On 2026-12-12 the public viewer was obtained using a normal public session and
its own published image/CSS resources. Its pages were rendered for reading;
OCR was used as an aid, then table images were visually inspected. The full
standard and its page images are not redistributed in this repository.

The directory identifies publication 2025-12-31 and implementation 2026-04-01.
Scope (printed p1, viewer p6) covers TCM constitution medical/public-health,
research, teaching and health-industry classification, with relevant staff.
The self-completed app questionnaire is a personal reference, not a substitute
for professional constitution assessment. Licensing/commercial reproduction
permission is not established by public online access; no license is claimed.

Printed p6 (viewer p11), section 5 / table 1 verifies:

- Raw score = sum of item scores; transformed score =
  `(raw - itemCount) / (itemCount * 4) * 100`.
- Balanced: score >=60 and all other eight <30 => yes; otherwise score >=60
  and all other eight <40 => mostly; otherwise no.
- Biased types: >=40 yes; 30–39 tendency; <30 no. With three-item integer
  scales the attainable tendency score is 33.333...; no rounding is used to
  cross a threshold.
- Annex A.1 items 2/3/4 are reverse-coded (6 minus answer).
- Annex A.6 has a female/male applicable item; only one is counted.

Printed pp7–9 (viewer pp12–14), A.1–A.9 were checked item by item. Baseline
wording was **not** a faithful transcription of several tables. The calculator's
formula, item counts, reverse coding and repeat-index guards were correct, but
wrong questions must not be salvaged by reusing their numeric answers.

Canonical mapping in ConstitutionQuestionnaire.swift:

| Table | Stable IDs in printed order |
| --- | --- |
| A.1 | energy, fatigue, lowMood, coldTolerance |
| A.2 | fatigue, shortBreath, palpitations |
| A.3 | coldBack, coldClothing, coldTolerance |
| A.4 | bodyHeat, drySkinLips, cheekRed |
| A.5 | heavyBody, softAbdomen, stickyMouth |
| A.6 | oilyFace, urineHeat, applicable (item3 or item4) |
| A.7 | pain, darkFace, darkLips |
| A.8 | lowMood, anxious, sensitive |
| A.9 | sneeze, allergy, hives, scratch |

29 scoring items share 26 independent questions. Repeated questions use one
answer identity. New records use `official-annex-a-20261212`; records without
that revision remain in the archive but are not certified/reassociated as
current valid questionnaires. Old immutable text reports are preserved and
labelled accordingly. Drafts include the same revision and validate keys,
ranges and step indices. Official wording is separated from the calculator.

Evidence digests (local documentary rendering; not a redistributed standard):

- Viewer HTML: 34787301dd79f451cf2ab15ee9f81f11dc614372755108075c5ac49467ece59c
- Viewer p11: 50e40492004afc11be9f9c9b6f6ee42eff994dfe51c0453caf206a5e66162d9e
- Viewer p12: c6fd9717a615bd13e0b7db7f1e575f1ee9bd10aca115f67bee6a17ed0084a033
- Viewer p13: 40993df48a2d7c2ee48a30ba1b625f1bd7ba85356f6a34d6f411fb06216fd202
- Viewer p14: 6cd2bc599b9df9ce072679905dd6d01f20c84402e2548f0ba36a3be9dbd2a0b2

General lifestyle education is explicitly separate from the scoring standard.
The public WHO 2020 physical activity/sedentary guidance page
https://www.who.int/publications/i/item/9789240015128 and Chinese Nutrition Society
https://dg.cnsoc.org/ were directly checked and linked for general lifestyle
principles. They are not cited as evidence of constitution-specific treatment.
Loading and post-save history share the same tested verified/unverified
partition; old records cannot re-enter the valid-result UI after saving.
No herbal treatment, prescription, disease probability or PPG-derived
constitution is produced. No single dominant constitution is forced.

## Pulse learning and manual records

Public-domain primary text references were read:
https://zh.wikisource.org/wiki/瀕湖脈學
https://zh.wikisource.org/wiki/診家正眼

The first treats 27 pulses; the latter includes 疾. 大 is shown as supplementary
pulse-body terminology, not silently inserted into a claimed universal list.
Each existing 28-pulse entry has a distinct palpation explanation, differential,
source bibliography, symbolic teaching parameters and sensor boundary. These
are edited educational explanations; ancient disease/treatment/death-prognosis
mappings are deliberately not reproduced as current medical findings.

The renderer accepts only a pulse name, never traces, archives or patient data.
Bands and timing represent teaching symbols, not measured force/depth/PPG.
Animations start paused, have play/pause, use native Reduce Motion to stay static,
and have equivalent explanatory text for VoiceOver. Broad source references
are not an independent expert validation of every editorial interpretation.

The interactive wrist map locates 2 wrists x 3 positions x 3 depths. It records
manual input only, states palm/elbow orientation and the radial-styloid landmark,
and never advises using phone pressure to find deep pulses. Organ theory is
kept in separately labelled functional-concept cards. Four-exam report content
is selected by exact current optical archive IDs (up to five latest explicit
associations), with source/date and verbatim professional transcription labels.

## Real waveform overlays

- Original-time mode retains each selected trace's actual points, channel,
  acquisition dates and segments. Each capture starts at its own elapsed zero;
  this is not simultaneous or beat-by-beat synchronization.
- Phase mode is available only after the first batch's unchanged geometry gates.
  Actual points in each accepted cycle are mapped to phase and unit height;
  no new sampling points or averaged synthetic waveform are generated.
- Show up to eight actual cycles per record; original-time mode remains complete.
- Duplicate archive identities / missing traces / wrong duration or channel are
  refused. Inconsistent/missing records are not replaced by historical values.
- Left/right rate-comparison gates (10 min, duration difference <=2 s, no time
  overlap, explicit hand tags) remain unchanged. Raw optical amplitude is not
  compared as pulse force, blood pressure, flow or vascular stiffness.

Notch / secondary peak investigation remains research-only. Relevant evidence:
Allen 2007, *Photoplethysmography and its application in clinical physiological
measurement*, DOI 10.1088/0967-3334/28/3/R01 (PubMed 17322588, verified via NCBI DOI search); and the first batch's verified contact
conditions review PMID42636044. Reflected PPG shape depends on contact, optics,
site, filtering and sampling; a visible bump is not automatically a validated
dicrotic notch. The app has no calibrated contact pressure or validated notch
reference dataset. Existing explicit unavailability is retained; no artificial
200 Hz cutoff, successful notch detector or inferred organ diagnosis is claimed.

## Native UI and exports

Shared system grouped surfaces, semantic colors and dynamic type replace the
main dashboard and capture/report/constitution/comparison surfaces. Start/stop
is a single safe-area bottom control with original test IDs. The dashboard
prioritizes measurement, latest actual result, verified constitution, trends,
then sources and optional professional learning. Data dictionaries and lifecycle
logic are reused, not replaced by preview fixtures.

History keeps native navigation, refresh, swipe deletion and confirmation;
archive rows show rate/date/hand/waveform availability and open the existing full
report. Text and source metadata accompany charts. PDF adds a real questionnaire
bar chart when a verified questionnaire is present; its exact record is stored
in the immutable snapshot. Existing text, per-round vector waveforms and bounded
2x PNG export remain. Explicit missing states are retained.

## Update-center intermittent UI failure

Prior failing run: 48918533261, ScreenshotsTests.swift:129, wait for
`完整性校验通过`. Same-parent PR run succeeded, so the historical failure's sole
cause was not proven. This batch removes URLSession file-URL streaming for the
local fixture; it reads real bytes with FileHandle, reports actual byte progress,
checks cancellation/generation IDs and size, then verifies the same SHA256
before publishing a verified file. Reset invalidates stale tasks. No fake
verification/progress, extended assertion timeout or assertion removal is used.
The original UI integrity assertion is retained for the final macOS CI.

## Acceptance and limits

Local isolated Swift6/Linux regression: 79 relevant tests passed before final
CI; structural checks and all changed Swift syntax parsing passed. The complete
unmodified package (including CryptoKit), native type checking and screenshots
must be checked in the final macOS CI, not inferred from Linux syntax parsing.
New UI tests cover honest empty states: light dashboard/questionnaire/knowledge/
teaching/manual map/history/archive and dark large-text dashboard/capture/hands.
An additional real simulator hardware-unavailable capture test opens the rejected
body report and asserts no effective pulse rate; no successful fixture is injected.
The screenshot gate requires all 11 new images as well as the original 22 iPhone
and two Watch images. The final UI suite has 21 test methods. Screenshot
job timeout increases to 45 min solely for this extra navigation coverage;
individual assertions remain unchanged. No manual duplicate CI is requested.

Still device/expert dependent: current iPhone physical lens placement, 3x30 s
thermal acceptance, actual off-latency, external paired ECG/PPG validation,
full VoiceOver focus traversal and Reduce Motion on hardware, expert review of
teaching interpretations and general lifestyle advice, reproduction licensing,
actual-data report/PDF/PNG visual acceptance. Simulator empty-state screenshots
do not prove these. First-batch acquisition gates remain intact.
