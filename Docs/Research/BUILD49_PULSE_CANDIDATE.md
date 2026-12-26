# Build 49 candidate: optical integrity, geometry and report export

Baseline: f521f396ff99dedb445796ad6017113f20274515, PR #37.
No build-number change, release-baseline change, merge, signing or IPA packaging.
Muse owns device validation and version assignment. Path claims are in PR #37.

## P0 changes

- Validate all RGB means in [0,1], including finiteness, before filtering.
- Independently acceptable RGB estimates must have spread <= max(5 bpm, 10%
  of lowest accepted rate); otherwise E-CHANNEL-CONFLICT, with no published
  estimate. This is a conservative experimental rejection rule, not a
  validated accuracy tolerance. Existing per-channel gates remain intact.
- PPGCaptureSafety checks monotonic uptime independently of frame PTS. Stop
  after 1.5 seconds without a successfully processed new frame, including
  placement, or after 45 seconds of continuous illumination including placement
  and settling. The cap does not reset when measurement starts. Thermal and
  interruption checks remain. No extension to the three-round target window.
- No historical substitution, new sampling points, or quality-gate relaxation.

## Experimental geometry

Algorithm optical-geometry-1 operates on the exact selected-channel archive.
It does not request a faster camera mode or claim 60 Hz on current hardware.
Current 30 Hz captures therefore show geometry as unavailable.

Conditions: valid 8+ second original trace, >=59.5 average samples/s (60 Hz
with timestamp jitter), maximum sample interval <=25 ms, no gaps >150 ms,
reference rate 40–180 bpm from the same accepted acquisition. Skip first second.
Bound inverted optical pulses by hysteresis-detected intensity maxima. Use a
linear local endpoint baseline, invert intensity, require optical modulation
>=0.2% DC, nonplateau interior apex and a single connected half-height region.
Every candidate cycle must agree within 20% of the independently accepted
period; do not drop interior failures. Require >=5 consecutive cycles covering
>=65% of the post-head window. Any failure returns an explicit unavailable code.
These research gates require paired-device testing; not clinical validation.

| Descriptor | Definition | Unit | Verification |
| --- | --- | --- | --- |
| Period | Actual boundary-to-boundary timestamps | ms | asymmetric 1 s triangle |
| Rise/fall | Boundary to sampled inverted apex / apex to next boundary | ms | 300 / 700 ms triangle |
| Half-height width | Last minus first actual sample >=half apex | ms | 500 ms, sample quantization tolerance |
| Relative amplitude | Baseline-subtracted apex / local endpoint DC | dimensionless, displayed % DC | 0.02/0.7 triangle |
| Normalized area | Trapezoidal integral of unit-height positive waveform | s | triangle area 0.5 s |
| Adjacent similarity | 1 minus RMS difference of unit-height cycles at 32 phases, using nearest real samples | dimensionless | identical and jittered cycles |
| Period stability | Population SD / mean of accepted periods | dimensionless, displayed % | periodic triangle |

No raw-waveform resampling/interpolation is stored or drawn. Feature times are
sample-quantized; the report prints maximum sample gap. Similarity uses phase
comparison only; it is not an accuracy or health score. Dicrotic notch and
secondary peaks remain unavailable. No geometry is equated with traditional
pulse force, pressure, compliance, flow, constitution or organ function.

## Reports / history

Optional per-round traces in saved snapshots preserve v1 JSON compatibility.
Revalidate channel, point data, round count and exact acquisition duration when
saving/loading; failed attempts cannot receive traces. History uses this saved
copy, without replacing it with current HealthKit/archive values.
PDF contains complete text followed by actual vector waveform pages for every
available round: channel, acquisition dates, sample count, time axis and brightness
range. Segments are drawn separately; no line crosses a missing-data gap.
User may generate a local 2x PNG long image from all PDF pages (1190 px wide,
maximum 8 pages for bounded memory), then explicitly share it. Longer reports
retain the complete PDF option. Temporary files use complete file protection
and explicit deletion; deleting PDF also deletes its generated image.

## Verification and remaining work

Local Swift 6.0.3/Linux validation: all 73 pulse/PPG/constitution tests pass,
including seven new test methods and expanded invalid-RGB cases. Structural
source checks and git diff whitespace checks pass. This is an isolated validation
copy, excluding the unrelated Apple CryptoKit update checker and unrelated tests;
it does not replace the unmodified package/macOS/iOS/watchOS/UI CI.

Device-required: actual torch cutoff and shutdown latency, 3x30 s thermal safety,
model-specific main-lens position, pressure/contact/illumination calibration,
paired ECG validation across skin tones, low perfusion and motion. Geometry is
research output only; no clinical accuracy claim.

Still outstanding from the full requested upgrade: full native UI redesign and
accessibility/screen-size audit, verified official constitution question text and
licensing audit, expanded source-reviewed 28-pulse teaching animations, validated
notch/secondary-wave detection, multiround waveform overlay, richer paired-device
validation. Existing manual 18-position records and existing questionnaires are
preserved; no claim that this patch completes those tasks. No personal reports
are uploaded and no NAS credentials are read or included.
