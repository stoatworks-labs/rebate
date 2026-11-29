# rebate

> **AI-assisted project.** This codebase was created with [Claude](https://claude.com/claude-code)
> (Anthropic), directed and reviewed by a human author. The film is measured rather than
> taken on trust: an offline harness drives the real plugin class in a headless GL context and
> reads each claim back out of the picture, with twelve negative controls to show every check
> can fail. On macOS, Resolume has **only checked v0.3.2's presets**: Arena 7.29 loads it, lists
> all six and recalls each one exactly through Arena's REST API, and each was drawn there as a
> still on a test picture, never watched moving. Otherwise the only host it's rendered in on a Mac
> is [oxbow](https://github.com/stoatworks-labs/oxbow), which is a real FFGL host but isn't
> Resolume. On Windows, a build of v0.1.0 loads, registers and renders in Resolume Arena 7.27.1
> with every control as declared, on software rendering; v0.3.2 on Windows: loads, registers and renders in Arena 7.27.1 on win-lab (Mesa llvmpipe) with every control as declared, 22 controls move the picture (Grain Seed inconclusive, as before), and all 6 presets are listed and recall exactly. The
> [OpenFX build](#openfx--resolve-vegas-nuke-natron) renders the same film on the CPU and is
> checked against the shaders pixel for pixel. As a Fusion tool in DaVinci Resolve Studio 21.1
> on macOS it renders what the fleet's command-line OFX test host does, to within 1/255, and
> it's never been in Vegas, Nuke or Natron. The numbers are all under [Status](#status).

Colour negative film, and the scan of it, as an FFGL effect for
[Resolume](https://resolume.com) Arena and Avenue and as an OpenFX plugin for
DaVinci Resolve, Vegas, Nuke and Natron. You get the orange mask, the grain, the light leaks
and the expired stock, and nobody has to wait a week for the lab to send the scans back.

The [project page](https://stoatworks-labs.com/software/rebate/) has the downloads, the [user guide](https://stoatworks-labs.com/software/rebate/guide/) and the video.

![A test card on a strip of 35 mm colour negative, scanned and inverted: fine grain, a warm light leak burning in from the right edge across the rebate, sprocket holes, and edge print reading PT400, 11A, >12 and 12A](docs/hero.png)

<sub>One frame, rendered by `rbtest`, the offline harness, rather than captured from
Resolume. The 400-speed portrait negative on a 35 mm strip, with a leak.</sub>

<!-- downloads:start -->

## Download

**[v0.3.2](https://github.com/stoatworks-labs/rebate/releases/tag/v0.3.2)** — prebuilt for macOS, Windows and Linux. Pick your platform:

<details>
<summary><b>macOS</b> — Universal (Apple Silicon + Intel)</summary>

| Build | Download | Size |
| --- | --- | --- |
| Universal (Apple Silicon + Intel) · .dmg disk image | [`rebate-0.3.2-macos-universal.dmg`](https://github.com/stoatworks-labs/rebate/releases/download/v0.3.2/rebate-0.3.2-macos-universal.dmg) | 312 KB |
| Universal (Apple Silicon + Intel) · .zip archive | [`rebate-macos-universal.zip`](https://github.com/stoatworks-labs/rebate/releases/latest/download/rebate-macos-universal.zip) | 256 KB |
| Universal (Apple Silicon + Intel) · .zip archive (OpenFX — Resolve, Vegas, Nuke) | [`rebate-ofx-macos-universal.zip`](https://github.com/stoatworks-labs/rebate/releases/latest/download/rebate-ofx-macos-universal.zip) | 269 KB |

</details>

<details>
<summary><b>Windows</b> — x64</summary>

| Build | Download | Size |
| --- | --- | --- |
| x64 · .exe installer | [`rebate-0.3.2-windows-x86_64-setup.exe`](https://github.com/stoatworks-labs/rebate/releases/download/v0.3.2/rebate-0.3.2-windows-x86_64-setup.exe) | 277 KB |
| x64 · .zip archive | [`rebate-windows-x86_64.zip`](https://github.com/stoatworks-labs/rebate/releases/latest/download/rebate-windows-x86_64.zip) | 145 KB |
| x64 · .zip archive (OpenFX — Resolve, Vegas, Nuke) | [`rebate-ofx-windows-x86_64.zip`](https://github.com/stoatworks-labs/rebate/releases/latest/download/rebate-ofx-windows-x86_64.zip) | 81 KB |

</details>

<details>
<summary><b>Linux</b> — x64</summary>

| Build | Download | Size |
| --- | --- | --- |
| x64 · .zip archive (OpenFX — Resolve, Vegas, Nuke) | [`rebate-ofx-linux-x86_64.zip`](https://github.com/stoatworks-labs/rebate/releases/latest/download/rebate-ofx-linux-x86_64.zip) | 734 KB |

</details>

All builds, checksums and release notes: [github.com/stoatworks-labs/rebate/releases](https://github.com/stoatworks-labs/rebate/releases).

macOS builds are signed and notarised and open normally. The Windows builds are unsigned, so SmartScreen warns once.

<!-- downloads:end -->

## The one idea

Most film looks are a lookup table. Rebate runs the process instead.

The clip is the **scene**. It exposes the three dye layers of a colour negative
through the overlap of their spectral sensitivities. Each layer is developed along
a characteristic curve (a toe, a straight line of slope γ, a shoulder) into dye.
The dyes are impure, so the film carries masking couplers to cancel out their
impurities, which is why a negative is orange. The dye is made of clouds in grain
cells. Then the flat orange negative is **scanned and inverted** the way a lab
scanner does it: divide by the base, set the levels, invert.

![The same card as the negative itself on a light box: an orange strip with clear sprocket holes, dark edge print, and the picture inverted and orange](docs/negative.png)

<sub>`View: Negative`: what's on the film before the scanner inverts it.</sub>

## What falls out

Nothing here is painted on afterwards. Each one is a stage of the process doing what it
does:

- **The orange negative.** The mask: coloured coupler wherever dye didn't form,
  carrying the very same unwanted absorption that dye would have had. `View: Negative`
  shows it, and the scanner divides it out.
- **Grain in the mid-tones.** Each cell holds N sites a dye cloud can land on, so
  the variance of the covered fraction is c(1 − c)/N: biggest at mid density, and zero in
  clear shadows and blocked highlights. Nothing's been tuned to put it there. `Stock`
  sets N and `Grain Size` the cell.
- **Blue shadows on expired stock.** Age fog is an exposure (radiation and heat in
  storage), so it goes through the curve: it lifts the shadows and not the
  highlights, and the top, blue-sensitive layer takes most of it. Scan it with the
  stock's normal profile and the blacks go blue and the highlights warm.
  `Auto Levels`, which is the lab re-measuring the roll, takes most of it back out.
- **The warm light leak.** Light through the base reaches the red-sensitive layer
  first. It's an exposure, so it saturates on the shoulder instead of piling up
  without limit, and it fogs the rebate along with the picture.
- **Cross-processing.** Reversal film through C-41: no masking couplers, a steep
  curve, and a scanner dividing by an orange mask that isn't there. The
  positive goes warm, most of all in the shadows, and the shift shrinks toward the
  highlights, where the mask it was expecting would have been used up.
- **The rebate.** The unexposed film round the frame, which prints black; the edge
  print, pre-exposed at the factory as a latent image, which prints light on it in the
  margins outside the holes, where 135 carries it; and the sprocket holes, clear, which
  clip to black. They're KS holes, the kind 135 has: 2.794 mm across the strip and
  1.981 mm along it, so on a strip running sideways they're taller than they are wide.
  The stock codes and frame numbers are made up. No real manufacturer's name or mark
  appears anywhere.

### The honest limit

The model is three layers with one curve shape between them, a 3×3 spectral
crossover and a 3×3 dye-impurity matrix. That's enough for every mechanism above, but
it isn't a spectral simulation of any real stock. The stocks are invented and described by
their parameters (γ, grain sites, fog, age), not measured from anything. Grain is
per output pixel rather than per micron of film, so it doesn't scale with the
frame. Real development has adjacency effects, interlayer inhibition and a
coupler chemistry I don't model, and a real lab scanner has a colour
matrix and a tone curve of its own, which here are one levels step and one gamma.

[![Rebate — colour negative film, and its scan, for Resolume](docs/video-thumb.png)](https://www.youtube.com/watch?v=E0fywpoLngg)

*[Watch it](https://www.youtube.com/watch?v=E0fywpoLngg) (56 seconds): the clip on its 35 mm
strip in a black rebate, the orange negative the scanner divides out, a light leak through the
base, three stops under to three over through the curve, an expired roll's blue shadows, grain
loudest in the mid-tones, and cross-processing. It's all the plugin's own output. An FFGL plugin
doesn't have a window to film, so the footage comes from this repo's offline harness
(`rbtest --pipe`, driven by a cue sheet) rather than a screen recording, and the clips are
Resolume's bundled demo media.*

*[Encoding, in DaVinci Resolve](https://www.youtube.com/watch?v=wS64wapYJAk) (42 seconds, for
v0.3.0): a linear clip left at sRGB, so it's decoded a second time and the film starves, then
Linear; the switch flipped on a grey clip; a seam across the frame where the display-encoded
clip at sRGB meets the linear clip at Linear, with 99.96% of pixels identical; and Linear on
display-encoded picture, flat and lifted. Rendered by DaVinci Resolve Studio 21.1 itself, with
the OpenFX build on its Fusion page, driven over Resolve's scripting API.*

## Controls

| Group | |
| --- | --- |
| **Scene** | Exposure (±6 stops), Stock (Fine 100, Portrait 400, Grain 800, Slide 100, Expired 400), Push (−1 to +3 stops of development), Age. |
| **Process** | Process (C-41, E-6, Cross), Mask On. |
| **Grain** | Grain Amount (0 to the full physical fluctuation), Grain Size (1–8 px cells), Grain Seed. |
| **Leak** | Leak Amount, Leak Edge (Left, Right, Top, Bottom), Leak Warmth, Leak Spread. |
| **Scan** | View (Positive or Negative), Auto Levels, Black Point, White Point (densities above the base), Scanner Gamma. |
| **Frame** | Format (Full, 6x6, 35 mm), Edge Text On, Frame Number, Mix. |
| **Colour** | OpenFX only: Encoding (sRGB or Linear), what the clip is and so what the output is. |

The defaults are the Portrait 400, normally exposed and developed, grain at about
a third of its physical fluctuation, scanned **manually** with the lab's C-41
profile, on a 35 mm strip. It's manual rather than auto so that Exposure, Age and Cross
do what they say out of the box. Turn on Auto Levels for footage that needs the
lab's help.

## Presets in Resolume's preset menu

From v0.3.2, Resolume's own preset menu (the dropdown at the top of the effect's panel) has six
presets for SW Rebate. Rebate has no Preset control, so all six are Arena-only. Each sets every
control it doesn't leave alone (below), so anything a preset doesn't mention goes back to its
default: a manual scan, C-41, Mask On, no leak. Picking Fine 100 Clean after Warm Leak takes the
leak away.

- **Fine 100 Clean**: Fine 100, normally exposed, light grain (0.25) in one-pixel cells. The
  cleanest film there is here.
- **Pushed 800**: Grain 800 a stop under and pushed two stops: more contrast, more fog, and heavy
  grain (0.45) in 2 px cells.
- **Expired Roll**: Expired 400 a stop over, with 0.2 of Age on top of its own, grain 0.5 in 2 px
  cells. The manual scan leaves the shadows blue and the highlights warm.
- **Cross-Processed**: Slide 100 under Cross, a stop under: steep, no orange mask, warm in the
  shadows.
- **Warm Leak**: the default Portrait 400 with a leak four stops over mid grey at its edge, at
  full warmth, falling off over half a frame height. It comes in from whichever edge Leak Edge is
  set to.
- **Orange Negative**: the default Portrait 400 in View: Negative, the film itself on a light box.

There's nothing to install: the first time Arena or Avenue loads Rebate, it writes them into
`Documents/Resolume Arena/Presets/Video Effects/SW Rebate/` (Avenue's own folders in Avenue)
before Resolume reads that folder. Loaded anywhere but Resolume it writes nothing, and the
OpenFX build carries none. No preset touches Format, Edge Text On, Frame Number, Grain Seed,
Leak Edge, Mix or Arena's own Opacity: the frame you've chosen, what's printed on the strip, the
grain's identity, which edge a leak comes from and how you're mixing it. Rebate only replaces a
preset it wrote and you haven't changed: edit one and yours stays, delete one and it stays gone.
Delete the `SW Rebate` folder to get them all back, or set `STOATWORKS_ARENA_PRESETS=off` to
stop it writing anything.

## OpenFX — Resolve, Vegas, Nuke, Natron

The same film also builds as an OpenFX plugin, **Rebate** in the **Stoatworks**
group, for DaVinci Resolve, Vegas Pro, Nuke and Natron. It renders on the CPU
across the host's threads. The stocks, the curves, the scanner's profile, every control's
conversion, the rebate's geometry, the edge print and the per-frame arithmetic are the same
C++ the Resolume build runs. The per-pixel passes are a line-for-line copy of its shaders
(`source/Render.cpp`), and `rbtest --cpu` renders both and compares them on every
`tools/verify.sh`. It has the same controls, the same groups, the same 0..1 ranges and the
same defaults, so the [user guide](docs/USER-GUIDE.md) covers both.

Releases carry it from **v0.2.0** on, as zips of their own beside the Resolume build's:
`rebate-ofx-macos-universal.zip`, `rebate-ofx-windows-x86_64.zip` and
`rebate-ofx-linux-x86_64.zip`. Take the one for your platform, copy
`Rebate.ofx.bundle` into the standard OpenFX folder, then restart the host:

```
macOS    /Library/OFX/Plugins/
Windows  C:\Program Files\Common Files\OFX\Plugins\
Linux    /usr/OFX/Plugins/
```

The macOS build is universal. The Linux build is x86_64 against glibc 2.28, so it
loads on Rocky 8, the oldest Linux Resolve supports.

**Colour.** The **Encoding** control (OpenFX only, in its own **Colour** group after
Frame) tells Rebate what the clip is. **sRGB**, the default, is display-encoded picture
(sRGB / Rec.709-style), which is what Resolume always hands over: Rebate decodes it
to light itself and encodes its output the same way. **Linear** is linear light, the
way Nuke and Natron work: Rebate takes it as light and hands back linear light, and
Mix blends the clip's own linear values. Resolve hands an effect the picture as the
grade has it, so use sRGB where that's gamma-encoded, and in a scene-linear or ACES
pipeline convert to linear around Rebate and use Linear. Given the same light, the
two differ by the output's encoding and nothing else: bit for bit in the harness,
and to 1/255 in five pixels of 230,400 in Resolve. Encoding is the transfer curve,
not the primaries, so the three channels reach the film's three layers as they come.
[A 42-second video](https://www.youtube.com/watch?v=wS64wapYJAk) shows both settings, and
both mistakes, in Resolve. A float clip stays float from end to end, with no 8-bit step
anywhere, and values above 1 are scene light above white, which the curve's shoulder
takes. 8- and 16-bit clips are widened to float once and an integer output is rounded
once, at the end. Transparent pixels are no light (premultiplied colour is the scene),
and the scan is opaque.

**What differs from the Resolume build, and why:**

- **Auto Levels measures every frame on its own.** The Resolume build settles the
  scanner's levels over a quarter of a second, with a one-pole filter on each frame's
  least and most dense blocks, which integrates over the frames the host has shown
  it, in order. An OpenFX host renders frames in any order, alone and several at once,
  so there's nothing to integrate: the OFX build takes the same measurement the
  Resolume build primes on, and doesn't smooth it. A cut is levelled at once
  rather than over a quarter second. It's off by default in both, and the plugin's
  description says so.
- **The grain runs on timeline time:** 24 film frames per second of timeline,
  `floor( frame / frame rate × 24 )`, so a frame grains the same way however and in
  whatever order it's rendered. The Resolume build takes seconds from the host's
  clock.
- **Resolve's Fusion page reports the frame rate on the effect but not on its
  clips; Rebate reads the effect's, and assumes 24 fps only where a host reports
  none.** So in Fusion the grain follows the timeline's rate, as it does wherever a
  host reports one (Resolve's Edit page does). A host that reports none gets 24,
  Resolve's default timeline rate, and there the grain moves on one film frame per
  timeline frame whatever the real rate is.
- **A reduced render scale** (a proxy or draft render) shrinks the grain cell with
  the picture, so the reduced render point-samples the full render's grain.
- **Texture filtering is exact float.** A GPU filters with fixed-point weights (the
  Apple GPU I measured this on rounds them to 8 bits), so in the 35 mm and 6x6
  formats the two builds differ by a few 8-bit steps along hard edges in the scene
  and in the edge print: 0.2–0.7% of pixels on a 1080p card made with hard edges on
  purpose, worst 18 of 255 under Cross. In Full, which reads the scene unfiltered, they
  differ in 12 pixels of 2 million. See [Status](#status).
- **Encoding (sRGB / Linear) exists only here.** Resolume always hands an effect
  display-encoded picture; an OpenFX host may hand over linear light.
- **No audio, beat sync or event buttons** to drop, because the Resolume build hasn't
  got any either. The About group is OFX's own: a credit line and proper buttons.

## Status

**v0.3.2, and still early days.** v0.3.1 (19 October 2026) turned the sprocket holes the
right way round in both builds: every release before it drew them through 90°. v0.3.0
added the OpenFX build's **Encoding** control (sRGB / Linear), and v0.2.0, the same day,
added the OpenFX build. Apart from the holes and the edge print, the Resolume build
renders as it did at v0.1.0. v0.3.2 adds the [presets above](#presets-in-resolumes-preset-menu)
and fixes four things in the Resolume build:

- **Auto Levels no longer jumps once, just after loading.** For its first few frames the
  effect runs on its own clock while it works out whether Resolume counts in seconds or
  milliseconds. The frame it switched to Resolume's clock took the gap between the two clocks
  as one step, so with Auto Levels on the levels moved 63% of the way to the new measurement in
  that one frame instead of settling over a quarter of a second. That frame now steps like any
  other.
- **It loads faster.** On a Mac, creating the first one ran a shell command to make the log
  folder, which took 3–6 ms, and an apostrophe in your home folder's name stopped the log being
  written at all. Creating one now takes about 25 µs, and the log folder is made without a shell
  when the effect first sets up its graphics.
- **It hands Resolume's graphics state back as it found it**, so it no longer disturbs other
  effects' drawing or Resolume's own. Ten pieces of state were left changed, among them how
  pixel rows are unpacked, the clear colour and the textures bound. And a host that left
  blending, scissor or culling on could change Rebate's own picture; the effect now turns them
  off while it draws.
- **A steady frame does no needless work.** The edge print was rebuilt in memory every frame
  only to find it hadn't changed; it's now rebuilt only when what it says changes.

Resolume draws each frame more than once, for its preview, its output and its thumbnails, at
the same time. Nothing in Rebate moves unless that time does, so every one of those draws gives
the same picture, and from v0.3.2 a check holds it to that.

### Measured offline, on macOS

`tools/verify.sh` passes on this Mac (M4 Max, macOS 26.4.1) against a fresh
universal Release build, running every check at **two rasters**, 320×180 and
1280×720, and the same checks also pass at 1920×1080, 640×480 and 333×187. Here's what
it shows, in numbers:

| check | result |
| --- | --- |
| `--curve` | for three negative stocks and all three channels, the straight line's slope reads back as **0.57948** for γ = 0.58 (band 0.57893–0.58004, from the curve's own shortfall inside its bends); the extended line meets fog **1.2e-3** log units from the toe and Dmax 1.2e-3 from the shoulder, against a derived 2.3e-3 |
| `--push` | +1 stop reads back γ × **1.15000** (stated 1.15, band ±0.0022) and fog **+0.030000** (stated +0.03, tolerance 2.1e-5) |
| `--mask` | a neutral wedge through C-41 with the mask, manually scanned: worst chroma **1.1e-6** in linear output RGB over 24 unclipped steps, **0.08** of a bound derived from float arithmetic |
| `--grain` | variance against c(1 − c)/N at seven densities: at c = 0.5, **1.9158e-2** against **1.9159e-2** (5σ interval ±1.4e-4, 921,600 samples); zero to **1e-21** at fog and at Dmax; the peak is at c = 0.5 in every channel |
| `--leak` | each half-stop of leak adds γ·log₁₀√2 = **0.0872** of density on the straight line, falling to **0.00001** 1.6 log units past the shoulder; the total never exceeds γ × latitude; at the edge the positive reads R 0.69 > G 0.30 > B 0.17 |
| `--cross` | every one of 22 unclipped steps scans R > G > B; the missing mask falls from **0.769** density unexposed to **0.003** at Dmax and never rises; no orange (0.033 against C-41's 0.802); γ 1.23 against 0.58 |
| `--rebate` | the holes transmit 1 − 1.4e-7 and measure **1.9810 mm** along the strip by **2.7940 mm** across it, 2e-4 mm from the KS hole's published 0.078 × 0.110 in; the border's density equals the unexposed picture's **exactly**; in the positive the holes and the border are **exactly 0** and the edge print reaches 0.84–1.0 |
| `--seed` | the same seed and frame twice: **0** differing values; another seed or the next film frame: 93% differ; the 320×180 render is bit-identical to the top-left of a 1280×720 one |
| `--resize` | across a resize to twice the raster the scanner's levels move exactly one smoothing step: **0.064493** of the way, α = 0.064493 |
| `--clock` | from v0.3.2: a host clock in milliseconds, an hour in as Resolume's is once a show's running, then one in seconds, with no unit declared, so the effect's own vote has to settle it. Every frame, the switch frame included, moves the levels exactly one smoothing step (α, within 1e-4). v0.3.1 moved them **0.632** of the way on the switch frame |
| `--glstate` | from v0.3.2: a host that leaves its own program, vertex array, framebuffers, buffers, clear colour, textures on units 0–3 with unit 3 active, blending, a depth test, scissor, culling, an unpack buffer and odd alignments set gets all of it back, and none of it reaches the passes. v0.3.1 left **10** items changed, and under that host **188,036** values of its picture differed |
| `--construct` | from v0.3.2: 50 constructions in a fresh process, the first about **25 µs** (budget 1 ms), no log folder made by any of them, and after InitGL a log in a folder with a quote in its name. v0.3.1's first took 3.4–5.6 ms, and through that folder logged nothing |
| `--alloc` | from v0.3.2: 40 steady frames (35 mm, edge print, grain and Auto Levels on) make **0** heap allocations. v0.3.1 made 80 |
| repeated draws | from v0.3.2, in `verify.sh`: 40 frames of the moving card with Auto Levels, full grain, a leak and the 35 mm strip, each drawn three times at one host time, are byte-identical to the same frames drawn once (and frame 39 differs from frame 40, so the comparison can see a change) |
| Arena presets | from v0.3.2: the preset XML compiled into the plugin is what `presets/arena.json` says (the preset kit's `build . --check`) |
| `--negative` | twelve perturbed models — γ × 0.9, push at half rate, Mask Off, couplers never consumed, grain ∝ density, a leak added after the curve, a cool leak, a scanner expecting no mask, opaque holes, holes turned through 90°, the seed left out of the hash, a resize that re-primes — each **fails** its check |
| mutation | one character of the shipped GLSL (`Capacity ) - a` → `Capacity ) + a` in the mask) was caught by `--curve`, `--push`, `--mask`, `--grain`, `--leak` and `--rebate`, then reverted |
| `tools/sweep.py` | all **22** controls measurably change the picture |
| shaders | all 6, as the plugin assembles them, compile through `glslc` |
| `--pipe` | 2.5 frames in, exactly 2 out; an unknown cue refused |
| the bundle | universal (`x86_64 arm64`), exports `plugMain`, ad-hoc signs; `oxbow` reports `SW Rebate` / `RB01` / `effect` and renders 120 frames through `plugMain` |

Render cost at the defaults, best of three runs of 60 frames after a warm-up,
`glFinish` both sides, on a GPU shared with other work: **0.20 ms** at 720p,
**0.33 ms** at 1080p, **0.54 ms** at 1440p and **1.19 ms** at 4K, which is under a
tenth of a 60 fps frame. Auto Levels adds its block reduction, about 0.6 ms at 4K.
Those are macOS figures only.

### In Resolume, on macOS

**Resolume Arena 7.29** (this Mac), v0.3.2: Resolume has only checked the presets. Rebate
loaded, and every one of the six is listed under SW Rebate and recalls exactly the values
`presets/arena.json` asks for, read back through Arena's REST API. Each was drawn there as a
still on a test picture; none was watched moving, so the fixes above are proven by the
harness, not in Resolume.

### In Resolume, on Windows

**Resolume Arena 7.27.1** (win-lab, Mesa llvmpipe, no GPU, 2026-09-24): a CI build of
v0.1.0 loads from Extra Effects and registers as `SW Rebate` / `RB01` / effect, all 28 host
controls match the declaration in name, order, type, range and default, it renders, and
Arena's log stays clean: 9 of 9 of the fleet gate's checks. 22 controls moved the
picture, 7 of them under a precondition; Grain Seed read inconclusive. Software
rendering says nothing about a GPU or about speed. v0.3.2 on Windows: loads, registers and renders in Arena 7.27.1 on win-lab (Mesa llvmpipe) with every control as declared, 22 controls move the picture (Grain Seed inconclusive, as before), and all 6 presets are listed and recall exactly.

### Not established

**In Resolume on macOS only the presets have been checked**, through Arena's REST API.
Nobody has watched Rebate in Arena's own window, moving, or in a show, and the v0.3.2 fixes
haven't been watched in Resolume. Everything else above the Resolume sections was compiled,
rendered and measured offline against the real plugin class in a headless CGL context, plus
an `oxbow` load. How 22 controls in six groups look
in Arena's inspector on a Mac, whether the stock list reads well, and what the host's clock
does to the grain's film frame over a long session are all untested. So far the look has
only been seen on a synthetic test card and on Resolume's bundled demo clips through
`rbtest --pipe` (for the project video), never on camera footage of people or
places. The [browser demo](https://rebate-demo.stoatworks-labs.com/)
runs the plugin's own five shaders in WebGL2, but its CPU half (the stocks, the
development, the scanner's profile and the film strip) is a hand port to
JavaScript, and nothing checks a port but a reader.

### The OpenFX build

Released at v0.2.0, with Encoding added at v0.3.0. Measured on the same machine on
2026-10-03 and 04:

| check | result |
| --- | --- |
| `rbtest --cpu` | the CPU passes against the real plugin's shaders at 16 settings (every Format, both Views, every Process, both scans, a leak, Mix, and float wedges carrying encoded values up to 4.6), with the CPU's texture filter matched to the one this GPU is **measured** to have (8-bit weights, rounded). Outside the edge print the 99.9th percentile of the difference is at most **0.0002** of an 8-bit step, and at most **39** pixels in a million (4 at 1080p) differ by more than half a step — grain cells flipped by ULP-level differences in exp and log. The edge print, magnified (above about 245 rows), stays under 0.13 of a step at the 99.9th percentile; minified, the GPU reads a mip chain the GL spec leaves to the driver, so it is reported and not bounded. With exact float filtering, as the plugin ships, at most **0.1%** of pixels differ by more than half a step. A control rendering the GPU at Portrait 400 and the CPU at Fine 100 fails at 40% of pixels. Passes at 320×180, 640×360, 1280×720 and 1920×1080 on the M4 Max, and at 320×180 and 640×360 on Apple's software renderer (12-bit weights; at most 97 per million) |
| the OpenFX bundle in a host | the fleet's CPU OFX test host (ofxprobe, from resolume-ofx-bridge) loads `com.stoatworks.rebate` as Rebate / Stoatworks with every control, group and the About block, and renders. A hard-edged 1920×1080 colour card through the OFX bundle is **byte-identical** to the same card through `rbtest --pipe --engine cpu` (the harness running `render::Apply` itself) at all 15 settings tried, so the OFX marshalling adds nothing |
| against the Resolume build | the same card through the FFGL plugin (`rbtest --pipe`) and the OFX bundle at 15 settings. In Full, which reads the scene unfiltered, **12** and **127** pixels of 2,073,600 differ (all but five by 1/255; the five are grain). In the film formats **0.19–0.72%** of pixels differ, worst **18/255** (Cross) at the default grain, all on the scene's hard edges and in the edge print; at Grain Amount 1, 0.05–0.10% differ by up to 53/255, where an edge's filtered value moves a grain site across its threshold. That is the GPU's 8-bit filter weights: the CPU render with its weights rounded the same way differs from the FFGL plugin at **0.001–0.03%** of pixels (0.28% under Mix 0.5, by one step). A control (the GPU at Portrait 400, OFX at Fine 100) differs at **39%** of pixels |
| Fusion's missing clip frame rate | Resolve's Fusion page reports the frame rate on the effect but on no clip, and the first OpenFX build, which read a clip's, failed there (found by the real-Resolve check on sibling ports). Under the test host's `--quirks fusion`, which is stricter and withholds the effect's rate too, the earlier build fails with `kOfxStatErrMissingHostFeature`; this one renders, **byte-identical** to a 24 fps host's render of the same frame and unmoved by the rate the host does not report. `tools/verify.sh` checks it when that host is available |
| in DaVinci Resolve | **Resolve Studio 21.1** on macOS (2026-10-04), the bundle as a **Fusion tool** at the default controls: it renders, and six frames rendered out of Resolve match the test host's renders of the same frames at 24 fps in every pixel but **one**, which is off by 1/255 |
| `rbtest --linear` | Encoding: Linear, which the shaders do not have for `--cpu` to compare, against the sRGB path on the CPU: the same frame as an sRGB clip and as that clip decoded to light by the film's own decode. In Full, at seven settings (both Views, both scans, every Process, a leak, Grain Amount 1, and a float wedge reaching about 35 in light), the Linear output re-encoded is **bit-identical** to the sRGB output in every channel of every pixel; at Mix 0.5 it is the clip's own values blended with the scan, to one ULP; 35 mm and 6x6 on a flat grey are bit-identical too (the check allows 1e-5: the gate's reduction averages light on one path and encoded values on the other, which moves a hard edge), holes exactly 0 on both. A control, the linear clip with the switch off, differs in 73% of channels. At 320×180 and 1280×720. `verify.sh` also sets `encoding` through ofxprobe: on a black-and-white card Linear renders darker than sRGB (mean 40.1 against 46.4 of 255), as an output left unencoded must |
| Encoding in DaVinci Resolve | **Resolve Studio 21.1** on macOS (2026-10-04), as a Fusion tool at Format Full with no grain, on a 640×360 card of a grey ramp, colour patches and a colour ramp. Rebate at sRGB, against a Custom Tool converting the clip to linear with the sRGB formula, Rebate at Linear and a Custom Tool converting back: **230,395 of 230,400 pixels identical**, five off by 1/255. Rebate at Linear on the unconverted clip differs at 98% of pixels, worst 61/255 |
| determinism | frame 9 of a changing sequence is byte-identical rendered alone, after frames 0–8 in one instance, and after 9, 3, 11 out of order; at 25 fps frames 0 and 1 share film frame 0 and grain identically, frame 2 does not |
| float | a float render and an 8-bit render of an 8-bit card are byte-identical after the host's rounding; `rbtest --cpu`'s float wedges carry values above 1 through both builds alike |
| bundle | universal, exports `OfxGetPlugin`, `CFBundleExecutable` is on disk, ad-hoc signs; CI builds it for Windows x64 and for Linux on AlmaLinux 8, and a stock Rocky 8 container dlopens it and lists its plugin |
| render cost | **~30 ms** per 1920×1080 frame on 16 threads (best of three runs of 10), **~250 ms** on one; **~40 ms** in the test host, which caps itself at 8 threads |

**Not established:** it's **never been loaded in Vegas, Nuke or Natron**, and in
Resolve only on macOS, as a Fusion tool: at the default controls, and with Encoding
at Linear in Full behind Custom Tool conversions. It's never been on the Color page, a
colour-managed timeline or ACES, so Linear has never met a host whose working space
is linear. The only other host it's met is the command-line test host, which renders at
scale 1, never tiles, and hands over 8-bit or float RGBA. 16-bit clips, RGB-only
clips, unpremultiplied clips and reduced render scales are handled in the code but
haven't been exercised by the test host, and I didn't check what Resolve handed the
plugin. The Windows build has only been compiled, and the Linux build only loaded;
neither has rendered in a host.

The [user guide](docs/USER-GUIDE.md) covers every control, what it does and why.

## Build

You'll need CMake 3.15+, a C++17 compiler, and the FFGL SDK submodule.

```bash
git clone --recursive https://github.com/stoatworks-labs/rebate
cd rebate
cmake -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --parallel
cmake --install build     # into ~/Documents/Resolume Arena/Extra Effects
```

macOS builds are universal (Apple Silicon + Intel) by default; add
`-DCMAKE_OSX_ARCHITECTURES=arm64` for a quicker dev build. Windows needs GLEW via vcpkg.

The same build also makes `build/Rebate.ofx.bundle`, the OpenFX plugin; copy it
into `/Library/OFX/Plugins` by hand. `-DBUILD_OFX=OFF` skips it, and
`-DREBATE_BUILD_FFGL=OFF` builds it on its own with nothing but a compiler (no FFGL
SDK, no GLEW), which is how the Linux job builds it.

## Building and testing

The offline harness renders the real plugin class without a window, on a synthetic 60 fps
clock:

```bash
./build/rbtest --out /tmp/frame.png --size 1920x1080   # the test card
./build/rbtest --list                                  # every control, kind and default
./build/rbtest --curve --push --mask --grain           # each claim, measured
./build/rbtest --leak --cross --rebate --seed --resize
./build/rbtest --clock --glstate --alloc               # Resolume's clock, its GL state, a steady frame
./build/rbtest --construct                             # a constructor takes microseconds (run it alone)
./build/rbtest --frames 40 --repeat 3 --out /tmp/f.png # every frame drawn three times, as Resolume does
./build/rbtest --negative                              # and the checks can fail
./build/rbtest --cpu                                   # the OpenFX build's CPU copy agrees with the shaders
./build/rbtest --bench                                 # 720p through 4K
./build/rbtest --bench-cpu --size 1920x1080            # the OpenFX build's CPU render
python3 tools/sweep.py                                 # no control is silently dead
tools/verify.sh                                        # all of it, on a fresh universal build
```

Every check takes `--size`, so run it at 320×180 as well as the raster you care about.
Footage goes through the real shaders with `--pipe`, in the fleet's frame format:

```bash
ffmpeg -i in.mov -f rawvideo -pix_fmt rgba - \
  | ./build/rbtest --pipe --size 1920x1080 --script cues.txt \
  | ffmpeg -f rawvideo -pix_fmt rgba -s 1920x1080 -i - out.mov
```

`--engine cpu` sends the same frames through the OpenFX build's CPU render instead
of GL, with no host.

The presets in Resolume's menu are `presets/arena.json`. `arena_presets.py build .`, from the
fleet's preset kit (stoatworks-backend/resolume-presets), turns it into the XML under
`presets/arena/`, which is committed and compiled into the plugin, and `tools/verify.sh` checks
the XML is current.

See [`CLAUDE.md`](CLAUDE.md) for the full command reference and
[`AGENTS.md`](AGENTS.md) for the model and the traps.

<!-- attributions:start -->
This project is built on other people's work — see [ATTRIBUTIONS.md](ATTRIBUTIONS.md).
<!-- attributions:end -->

## Licence

MIT — see [LICENSE](LICENSE).
