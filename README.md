# bidama-saiban

saiban (裁判): the trial — a blind verdict on an artifact against its spec.

saiban (裁判): a blue bidama: the judge plane: blind verdicts on an artifact against its spec, position-swapped and identity-blind, calibrated against gold.

## Use

In a project's Bluefile:

```
source("bidama-saiban", "github:pleme-io/bidama-saiban", "bidamas")
```

Then reach `saiban::blind_context`, `saiban::judge`, `saiban::order_pair`,
`saiban::calibration`, and the `saiban::verdict` record.

## Shape

| Piece | Job |
|---|---|
| `blind_context` | spec + artifact reference; NO field an author's reasoning can travel through |
| `verdict` | `:pass` / `:fail` / `:abstain`, a confidence, evidence rows |
| `judge` | injected transport, refusals as data (kyohi), never a throw |
| `order_pair` | seeded position swap (the coin advances the seed: raw first draws are not uniform) |
| `calibration` | judge-vs-gold counts; abstention is a signal, not an error |

## Test

```
BLUE_PATH=bidamas blue test bidamas/saiban/saiban.b
```
