# AGENTS.md — Rebate

Onboarding for whoever (or whatever) picks this up next. `CLAUDE.md` is the short
command reference; this is the *why*. Read "What is actually verified" before you
tell anybody this works.

---

## What the plugin is

Colour negative film, and the scan of it, as an FFGL 2.1 effect (`RB01`, shown as
`SW Rebate`) for Resolume Arena and Avenue. C++17 + GLSL 4.10, CMake, universal
macOS `.bundle` and a Windows `.dll`. MIT, public at
`github.com/stoatworks-labs/rebate`.

Since 2026-10-03 it also builds as an **OpenFX plugin** (`com.stoatworks.rebate`,
shown as `Rebate` in the `Stoatworks` group) for Resolve, Vegas, Nuke and Natron:
a CPU render that links the same model, controls, frame geometry, font and
per-frame arithmetic, and carries the one thing written twice — the per-pixel
passes — in `Render.cpp`, checked against the shaders by `rbtest --cpu`. See
"The OpenFX build" under what is verified, and its decisions and traps.

Built 2026-09-23 in one session from the fleet's templates and
`specs/SPEC-rebate.md`: rosette for a subtractive model in densities, plumbicon for
a photochemical response with a tolerance table, pitch for the harness, the
verify script and the negative controls, regauss for grouped controls, tinsel for
`PassBuffer`, the sweep and CI, graticule for the 5x7 font.

---

## The one idea

**A film look is usually a LUT. This is the process.**

The clip is the scene. It exposes three layers of a colour negative; each is
developed along a characteristic curve into dye; the dyes' impurities are
cancelled by the orange mask; the dye is realised as clouds in grain cells; and a
scanner divides out the base, sets its levels and inverts. Every artefact an
operator would call "film" is one of those stages doing what it does:

| the stage | what comes out |
| --- | --- |
| masking couplers: coloured where no dye formed | **the orange negative**; neutral colour after inversion |
| a Poisson draw of dye clouds per grain cell | **grain** with variance c(1 − c)/N: loudest in the mid-tones, gone in clear shadows and blocked highlights |
| age fog as an *exposure*, the top layer taking most | **blue shadows and warm highlights** on expired stock, scanned with the fresh profile |
| a leak as an exposure through the base | a **warm** leak that **saturates** on the shoulder and fogs the rebate too |
| reversal film (no couplers) developed in C-41 | **cross-processing**: steep, no mask, and a scanner dividing by a mask that is not there — warm, most in the shadows |
| unexposed film, a latent edge print, clear holes | **the rebate**: black border, light edge print, black sprocket holes |

The pipeline, in order:

1. **Scene.** sRGB decode to linear, `× 2^Exposure`.
2. **Layer exposure.** A 3×3 spectral crossover (rows sum to 1, so a neutral scene
   exposes the three layers equally), `× speed` per layer, `+ age fog exposure`,
   `+ the leak`, `+ the latent edge print`. Then `x = log10 H`.
3. **Development.** Coverage `c(x) = (sp(x − Toe) − sp(x − Toe − L)) / L`, with
   `sp(u) = ln(1 + e^{ku}) / k` and k = 6 per log unit. `c` is the fraction of the
   layer's developable grains that developed.
4. **Dye.** `a = Fog + γ L c` for a negative (the mirror image for a reversal
   image). The straight line's slope is γ to within `γ(e^{−k dt} + e^{−k ds})`, and
   its extension meets Fog at exactly `x = Toe` and `Fog + γL` at exactly
   `x = Toe + L`: the harness reads those back.
5. **Channel density.** `D = Base + a + U a + Couplers · U (Capacity − a)`, where U
   is the dyes' unwanted absorptions (zero diagonal). The last two sum to
   `U · Capacity` whatever the dyes are — the orange base.
6. **Grain** acts on `c`, in the scan pass: N sites per cell per layer, each
   covered with probability exactly c (at least one cloud of a Poisson draw with
   mean −ln(1 − c)), `c' = c + Amount (K/N − c)`.
7. **Scan.** `T = 10^{−D}`. `View: Negative` shows T on a light box. `View:
   Positive`: manual — subtract the profile's base, one black point and one white
   point for all three channels — or auto — per-channel levels from the frame's
   least and most dense blocks, smoothed over time. Then
   `out = (10^{R p} − 1) / (10^R − 1)`, exactly 0 at p ≤ 0 and 1 at p ≥ 1, with
   `R` the scene log range the levels span (by the profile's γ) times Scanner Gamma.

### What falls out, and what does not

- **Neutral stays neutral** through C-41 with the mask under a manual scan, to
  1e-6 — without any special case. It is the mask's arithmetic.
- **Auto Levels hides a missing mask on neutrals.** An uncancelled impurity on a
  neutral is a per-channel *scale*, and per-channel levels remove scales. That is
  historically true (the mask was invented for printing at fixed filtration) and it
  is why `--mask` runs a manual scan.
- **The grain peak is not placed.** c(1 − c)/N is what a binomial count does.
- **Not modelled:** spectral dye curves (three numbers per dye), interlayer
  effects, adjacency (edge) effects, a real scanner's colour matrix and tone curve,
  halation, gate weave, dust. Grain is per output pixel, so it does not scale with
  the frame. The stocks are invented and described by parameters, not measured.

---

## The shape of the code

| File | What it is |
| --- | --- |
| `source/Model.{h,cpp}` | The film as numbers: curve constants, base, impurities, crossover, ageing, the five stocks, `Develop()` (stock × process × push → curve), `ScannerProfile()`, the `Perturb` hook bits. `Coverage`/`Dye` in double, for the harness to choose inputs with. |
| `source/Controls.{h,cpp}` | What a 0..1 slider means, with inverses. Neutral positions land exactly in binary. |
| `source/Frame.{h,cpp}` | Film geometry in millimetres (gate, perforations, print bands, the centre crop) and the edge-print bitmap. |
| `source/Render.{h,cpp}` | No GL. `HostValues` (every control as the FFGL host holds it; its member defaults ARE the plugin's defaults, both builds) and `Prepare()` (the per-frame arithmetic: stock, curve, profile, speed and age fog, the leak's spectrum, the grain's film frame), which both builds call; and `Film`/`MeasureLevels`/`Scan`, the CPU mirror of the film, blocks + levels and scan shaders for the OpenFX build. Every mirrored function says `//= mirrored` and names its GLSL; `Shaders.cpp` names this file beside each pass. One branch has no GLSL: `Uniforms::linearClip`, the OpenFX build's Encoding: Linear. |
| `source/ofx/RebateOFX.cpp` | The OpenFX plugin: describe, parameters, marshalling OFX pixels to float and back, `render::Apply` across the host's threads. No per-pixel arithmetic of its own. |
| `source/ofx/StoatworksAboutOFX.h`, `external/openfx/` | Generated About block for OFX (sync-about.py writes it); the fleet's vendored OFX SDK subset (BSD-3). |
| `source/Font.{h,cpp}` | graticule's 5x7 font, unchanged. |
| `source/Shaders.{h,cpp}` | `kModel` (the GLSL library) and the five pass bodies, assembled at run time. |
| `source/PassBuffer.*` | tinsel's FFGLFBO with the leak fixed. |
| `source/Rebate.{h,cpp}` | The plugin: parameters, the clock, buffers, the passes. |
| `source/GLState.h` | `HostGLState` (v0.3.2): the host's GL state saved on entry to InitGL and ProcessOpenGL and put back on every way out; blend, depth, scissor and cull off while the passes draw. |
| `source/ArenaPresets.{h,cpp}`, `cmake/ArenaPresets.cmake` | The fleet preset kit's installer and embedder, vendored by the kit's `sync.sh` (v0.3.2). Never edited here. |
| `presets/arena.json`, `presets/arena-schema.json`, `presets/arena/` | The six Arena presets by hand; Arena's own control list, harvested; the XML the kit builds from the two, committed and compiled in. |
| `source/Diag.{h,cpp}` | A log file, for the shader that will not compile. Opened by InitGL, never the constructor. |
| `tools/rbtest/` | The offline harness: renders, measures, benchmarks, pipes, dumps shaders; `--cpu` compares the OpenFX build's CPU passes with the shaders, `--linear` holds their one unmirrored branch (Encoding: Linear) to the sRGB path, `--pipe --engine cpu` runs footage through them, `--bench-cpu` times them. From v0.3.2 also Resolume's habits: `--clock`, `--glstate`, `--construct`, `--alloc`, and `--repeat N` on any render. |
| `tools/sweep.py` | No control is silently dead. |
| `tools/verify.sh` | All of it, at two rasters, plus the release-time checks done locally. |
| `demo/` | The browser demo. `plugin.js` holds a copy of every shader piece and of the glyph table, and a PORT of Model, Controls, Frame and the per-frame arithmetic; `vendor/` is the shared kit and is not edited here. |
| `demo/tools/check_shaders.py` | The demo's copies have not drifted (run by `verify.sh`). |

Five passes: **copy** (float, no mips) → **film** (exposure and development to mean
coverage, RGBA32F; alpha carries the hole fraction and the picture flag) →
**blocks** (≤ 64×36 mean channel densities of the picture area; Auto Levels only) →
**levels** (2×1 ping-pong: least and most dense block, smoothed) → **scan** (grain,
dyes, mask, transmittance, scanner, mix; straight to the host).

CMake: `rebate_model` (OBJECT, no GL: Model, Controls, Font, Frame, Render) is
linked by everything; `rebate_core` (OBJECT: the FFGL plugin, shaders, buffers) and
the `Rebate` bundle and `rbtest` sit behind `REBATE_BUILD_FFGL`; `RebateOFX` behind
`BUILD_OFX`. `-DREBATE_BUILD_FFGL=OFF` configures with nothing but a compiler, which
is what the Linux job does. Every final target names `rebate_model` itself: an
OBJECT library's objects do not travel through a second OBJECT library.

---

## Traps

Roughly in the order they will bite.

### ☠️ glGenerateMipmap on a 4K float picture is 11 ms

The first bench put the defaults at 12.3 ms a frame at 3840×2160 — three quarters
of a 60 fps frame. Grain was the obvious suspect and was innocent (the same figure
with Grain Amount 0). Disabling one pass at a time found it: `GenerateMipmaps()` on
the RGBA32F scene copy, which exists so the film formats can reduce the scene into
the gate. Without it the whole plugin is 1.2 ms. The film formats only ever reduce
by about 1.6×, so four bilinear taps a quarter of the footprint either side of the
pixel centre stand in for the mip level. Do not put the mip chain back without
timing it, and time every pass on its own before optimising the one that looks
expensive.

### ☠️ White is not exactly 1 after the sRGB encode

`--cross` first failed 18 of 23 steps, all of them saturated white. The clip test
asked `max(rgb) >= 1.0`, but `1.055 × pow(1, 1/2.4) − 0.055` in float is 1 − 1 ULP,
so a clipped step read as unclipped and its equal channels as "not R > G > B". The
same bug inflated `--mask`'s unclipped count from 24 to 36 (harmlessly: a clipped
step's spread is zero). Black is exact — `expand()` returns 0 for p ≤ 0 by
construction — white is within 1e-5. `clipped()` in the harness says so, once.

### ☠️ Auto Levels normalises away the things the controls are for

With Auto Levels as the default, Expired 400 looked like Portrait 400, Exposure did
almost nothing, and the cross-process lost its missing-mask shift: per-channel
levels remove per-channel offsets and scales, which is exactly what age fog, a
missing mask and an exposure change are to a first order. That is what a lab does,
and it is not what an operator reaching for Age expects. The default is a manual
scan with the stock's C-41 profile; Auto Levels is there for footage.

### ☠️ Age as a density offset cancels; age as a slow top layer goes yellow

The spec asks for blue-cast shadows on expired stock. Two first attempts could not
give them. Fog as a *density offset* is uniform, so it is in the rebate too and any
base measured from the film cancels it. Speed loss in the blue layer means *less*
yellow dye, which inverts to *yellow*, not blue. What gives blue shadows is fog as
an **exposure** (background radiation and heat are exposures), going through the
curve so it lifts the shadows and not the highlights, scanned against the stock's
*fresh* profile. The first constants let the speed loss dominate (a yellow cast
everywhere); `kAgeFog` and `kAgeSpeedLoss` were then set by eye on the test card so
the fog shows — the direction is structural, the magnitudes are a choice. With
Auto Levels on, the lab takes most of it back out, which is also true to life.

### ☠️ The leak ladder in whole stops put one rung on the straight line

`--leak` asserts each rung's density increment equals γ × the rung's log step
where both ends are at least one log unit inside the bends. The straight line of
this curve is 0.7 log units long by that definition, and whole-stop rungs (0.3 log)
landed only one increment inside it. Half-stop rungs give three. A check that
cannot find the region it tests should fail, and it did (it requires two).

### Implicit derivatives inside a non-uniform branch (caught in review)

The edge print is read inside `if( in the band )`, and the band is not uniform
across a pixel quad; implicit derivatives there are undefined, which on another
driver means garbage mip selection. Caught reading the shader before it ever ran
wrong here: it reads `textureGrad` with the footprint computed from `MmPerPixel`.

### ☠️ A GPU's bilinear filter is 8-bit fixed point; the CPU's is not

The first `rbtest --cpu` put the OpenFX build 0.1–0.3% of pixels more than half an
8-bit step from the shaders in every film format, up to 14 steps under Cross, and
nowhere in Full. All of it sat on the scene's hard edges and in the edge print —
the two things the film pass reads through `GL_LINEAR`. Rounding the CPU's
bilinear weights to 8 fractional bits took it to a few pixels in a million;
truncating them made it worse. So this GPU rounds its weights to 1/256, and a
float CPU filter is the *better* answer, not the GPU's. The OpenFX build ships
with exact weights; `render::Uniforms::filterBits` is a test hook that makes the
CPU filter like a GPU, and `rbtest --cpu` **measures** the GL's filter first (a
2×1 ramp read at 4096 points: 2^bits + 1 distinct values) rather than assuming 8 —
Apple's software renderer, which CI has, turned out to round to 12 bits.

### ☠️ c × (1 / 255) is not c / 255

The OFX bundle through the test host differed from `render::Apply` run by the
harness on the same card — same code, same build — in a handful of pixels, by up
to 4/255. The harness normalises an 8-bit code by dividing (as GL's normalised
upload does); the marshalling, copied from macroblock, multiplied by a reciprocal,
and for some codes that is an ULP away. An ULP is nothing to a colour, but a grain
site is covered when a 24-bit hash falls under `uint( c × 2^24 )`, so it moves a
site across its threshold now and then. `gather()` divides; the two are now
byte-identical at fifteen settings.

### ☠️ Fusion's clips have no frame rate, and a missing property is a thrown exception

Found by the lead in a real Resolve Studio 21.1 on the fleet's sibling ports
(2026-10-03): as a Fusion tool the render job failed, "could not be processed
successfully". Resolve's Fusion page reports `kOfxImageEffectPropFrameRate` on
the effect, at the timeline's rate, but on no clip, nor the clips' Unmapped rate
and range (measured 2026-10-04); the Support library's `getFrameRate()` on a clip
throws `PropertyUnknownToHost`, and out of `render` that is
`kOfxStatErrMissingHostFeature`. Rebate's first OFX build read the source clip's
rate, then the output's, unguarded, for the grain clock. Every host property the
plugin reads (the frame rate, the clips' premultiplication) now goes through a
helper that catches and falls back, so in Fusion the grain clock gets the effect's
rate. It reads no frame range, no Unmapped pair and no render-status property. The
test host's `--quirks fusion` is stricter than Fusion, withholding the effect's
rate too, and verify.sh runs it.

### The minified edge print belongs to the driver

Below about 245 rows (35 mm) or 430 (6x6) one output pixel spans more than a glyph
pixel and `textureGrad` minifies, reading a mip chain `glGenerateMipmap` built from
a non-power-of-two R8 texture. The GL spec leaves that filter, and the level of
detail arithmetic, to the implementation, and the CPU's 2×2 box chain differs from
Apple's by up to 77 steps on single glyph pixels at 180 rows. It is a stand-in,
and `--cpu` reports those rows rather than bounding them. Above those rasters the
print is magnified, one bilinear level, and is mirrored.

### ☠️ The standards' "width" runs across the film

SMPTE 139 / ISO 491 give the KS hole as 0.110 in wide by 0.078 in high, and wide
means ACROSS the film: the height is along it, in the direction of travel. Up to
v0.3.0 the hole was drawn with its 2.794 mm along the strip and its 1.981 mm across,
so on a sideways strip the holes were wider than tall, and the print bands sat in
the 1.5 mm that left between the holes and the picture. Turned the right way the
holes reach 4.80 mm in, which leaves 0.7 mm, so the print moved to the margins
outside the holes, where 135 has it. Nothing caught it, because every check took
the hole's size from `Frame.h`: `--rebate` now measures each hole out of the
picture against the published inches, and the turned hole is a negative control.
`Frame.h` names them `kPerfAlong` and `kPerfAcross` so the question cannot come
up again.

### ☠️ A backtick in a shader comment blanks the demo

`plugin.js` holds each shader piece in a JS template literal, so a backtick in a
GLSL comment ends it, and the whole module fails to parse: the page renders nothing,
with only a `SyntaxError` in the console. `check_shaders.py` compared it equal,
because its pattern read on to the literal's real end and the C++ carried the same
text, and `node --check demo/plugin.js` exits 0 on the broken file. The checker now
rejects a backtick in a shader body, and `verify.sh` parses the page with
`node --input-type=module --check`. No backticks in GLSL, then.

### ☠️ Mutation-test only a committed tree

pitch's trap, observed rather than repeated: the mutation below was applied to a
clean, committed tree and reverted with `git checkout`, so nothing uncommitted was
lost with it.

### Inherited from the fleet, and all still true here

`ScopedFBOBinding` does not restore the viewport (the host's is captured first and
put back before the scan pass); every `ffglex::Scoped*` clears to 0 on exit, not to what
it found (so `HostGLState` puts the host's back, below), so every
`Ensure()` and the edge-print upload happen before anything binds a texture;
`FFGLFBO::Release()` leaks the colour texture, which is why `PassBuffer::Destroy()`
deletes it first; `SetParamInfo` clamps a STANDARD default into 0..1 before
`SetParamRange` can widen it; the core is an **OBJECT** library; `SetTextParameter`
must return `FF_SUCCESS` for the About block; the harness drives a synthetic clock;
`nm | grep -q` fails under pipefail when grep succeeds; an option's range reads back
0..1 whatever its element count; Resolume's clock overflows a float, so the grain's
film frame and the levels' smoothing step are reduced in double; the scanner's
levels are primed on the first frame (and whenever Auto Levels is switched on), so
there is no one-pole ramp from zero after a clip trigger; the level buffers are
2 × 1 and are never reallocated on a resize.

### Declare the output frame-varying, or Fusion repeats a generator's first frame

`getClipPreferences` calls `setOutputFrameVarying( true )`. The grain changes with
the frame's time. Without that declaration a host may treat the output as fixed
while the inputs and parameters hold still. Measured 2026-10-04 in Resolve Studio
21.1's Fusion page: every fleet generator rendered frames 20-22 byte-identical, none
having declared it, and with the declaration they animate.

A tool fed by a MediaIn is re-rendered every frame either way, so in Fusion this
changes nothing visible; the declaration is still the correct one, and other hosts
(Nuke, Natron) cache by it.

The flag changes no pixels: `ofxprobe` renders byte-identical with and without it,
on a moving sequence, on a still and under `--quirks fusion`.

### Resolume's habits, found for v0.3.2

Each has a check. The four fixes' checks fail on v0.3.1's code (the numbers are from
runs against it); the repeat step guards a property rather than a fix, and no v0.3.1
figure is claimed for it.

**Resolume draws every instant two or more times** (preview, output, thumbnails),
SetTime repeating the same time. Rebate needs no repeat guard, and this is why: the
grain is a pure function of the film frame, `floor(now × 24)`, and the levels step by
dt, which is 0 on a repeat, so α = 1 − e^0 = 0. Keep it that way. Anything new that
steps per call rather than per host time (a counter, an envelope, a one-pole with dt 0
that snaps instead of holding) needs the fleet's guard (`kRepeatSeconds` 0.0005,
`kMaxRepeats` 8). verify.sh's "repeat" step proves it holds: 40 frames of the moving
card with Auto Levels, Grain Amount 1, a leak and the 35 mm strip, `--repeat 3`
against `--repeat 1`, `cmp`'d, with frame 39 against frame 40 as the control that the
comparison can see a change.

**The clock change-over stepped across two clocks.** Until the unit is voted (the
host's step against a steady clock's, four agreeing frames) the plugin runs on the
wall clock. On the frame it settled, dt was the host's reading minus the last wall
reading: the gap between two clocks' origins, which on Resolume (an hour in) the
0.25 s clamp turned into the levels moving 1 − e^{−1} = 0.632 of the way in one frame.
`hostClockFrom` now makes that frame step from the previous frame's reading on the
host's clock, in the unit just settled. **Never take a step across a change of clock
source.** `--clock` is the one check that declares no unit (the others declare seconds
through a test hook), drives the wall clock in lockstep through
`SetWallClockForTest`, and starts the host an hour in, in milliseconds and then in
seconds: every frame must close exactly α of the gap, within 1e-4. v0.3.1: 0.632 at
frame 4.

**The host's GL state was reset, not restored.** `ffglex::Scoped*` resets to 0 on
exit, not to what was bound; the scan pass's three interleaved sampler scopes unwind
wrongly (unit 2 cleared, unit 0 made active, then "unit 1" cleared on unit 0), so the
levels texture stayed bound on unit 1; the edge print's upload left
`GL_UNPACK_ALIGNMENT` at 1; `PassBuffer::Clear` left the clear colour at transparent
black; the scan pass bound the host's framebuffer for reading as well as drawing.
And a host's blend, depth test, scissor, culling or bound unpack buffer reached the
passes. `HostGLState` (`GLState.h`) wraps InitGL and ProcessOpenGL: it saves and puts
back the viewport, clear colour, units 0–2 (the ones the passes bind) and the active
unit, program, vertex array, the read and draw framebuffers, the array and unpack
buffers and the unpack alignment and row length, and turns blend, depth, scissor and
cull off, unbinds any unpack buffer and reads rows packed while the passes draw. `--glstate` hands over a host far
from the defaults (its own program, vertex array, framebuffers and buffers, textures
on units 0–3 with unit 3 active, blending, depth, scissor, culling, an unpack buffer,
odd alignments and row length) and finds nothing changed. v0.3.1: 10 items left
changed, and 188,036 values of the picture differed under that host.

**A constructor must not shell out or touch the disk.** `diag::init()` ran in the
constructor, and on macOS made the log folder with `std::system("mkdir -p '…'")`: a
shell forked inside the host, 3.4–5.6 ms in the first constructor, and a quote in the
path ended the shell's quoting, so no folder and no log. Arena 7.29 deinitialises one
instance on another thread while it constructs the next, and the SDK's prototype can
be deleted mid-instantiateGL behind a slow constructor. InitGL now calls
`diag::init()`, which makes the folder with mkdir(2), a component at a time.
`installBundled` (the presets) is the one thing the constructor does that touches the
disk, only inside Arena or Avenue, and its logger (`presetLog`) opens the log then.
`--construct` must run alone or first, since only a process's first constructor shows
the cost: 50 constructions, the first under 1 ms (25 µs measured), no folder made by
any, and after InitGL a log in a folder with a quote in its name (rbtest makes one
unless `REBATE_LOG_DIR` names one) that says the plugin loaded. verify.sh runs it
twice, quoted and plain.

**A steady frame allocated on every call.** `uploadText` built the whole edge-print
strip (a vector, a string, every label drawn) only to compare its key with the last.
`frame::KeyOf` writes the key into a stack buffer first, and the strip is built only
when it differs. `--alloc` replaces the global `operator new`, counts this thread's
allocations inside ProcessOpenGL over 40 frames (35 mm, print, grain, Auto Levels):
0, against v0.3.1's 80. The demo's `keyOf` is the same change.

---

## Would this hold on another rasteriser, at another raster?

One line per check. Every tolerance is derived, not fitted; every check ran at
320×180 and 1280×720 in `verify.sh`, and at 1920×1080, 640×480 and 333×187 by hand.
Densities are read from the Negative view through a float framebuffer; the read
error `kDensityRead` = 1e-5 is four times the 2.7e-6 that a density summed from six
correctly-rounded terms of magnitude ≤ 4 (1.4e-6), `exp2` (3 ULP, GLSL 4.10 §8.2)
and the sRGB encode's `pow` (≈ 9 ULP, × 2.4 on decode) can account for.

| check | what it measures | tolerance and where it comes from | raster dependence |
| --- | --- | --- | --- |
| `--curve` slope | secant slope of each channel between the first and last wedge steps ≥ 1 log unit inside both bends | **[γ(1 − e^{−k dt} − e^{−k ds}), γ] ± 2·read/span**: the mean-value theorem on the curve's own derivative bounds (0.57893–0.58004 for γ 0.58) | none: the wedge is a float texture and the step centres are sampled, so x is exact at any raster wide enough for 41 steps (≥ ~2 px each) |
| `--curve` toe, shoulder | where the extended secant meets the measured floor and ceiling | the softplus residual `(γ/k) e^{−k m}` at the fit points and at the floor/ceiling steps, plus the slope's error carried over the extrapolation, over the slope: **2.3e-3** log units | none |
| `--push` | ratio of two measured slopes; difference of two measured floors | ratio: the two slope bands combined (**±0.0022** on 1.15); fog: 2 × read + both floors' residual 2.1 log units below the toe (**2.1e-5**) | none |
| `--mask` | max − min of linear output RGB at every unclipped step, manual scan | `R ln10 10^R/(10^R − 1)` × (2 × 1.4e-6 + ½ ULP of the profile base)/(White − Black), + 16 ULP relative (exp2, pow), + 8 ULP absolute (`10^x − 1`). **Not** exact cancellation: the mask and the profile are summed in different orders, and the bound says by how much | none; ≥ 10 steps must be unclipped |
| `--grain` interior | sample variance over all W×H pixels vs `(Dmax − Dmin)² c(1 − c)/N` with c, Dmin, Dmax measured | **5σ of the sample variance's own sampling distribution**, `(μ4 − σ⁴(n−3)/(n−1))/n` with the binomial's μ4; 5.6e-4 at 320×180, 1.4e-4 at 1280×720 | the interval shrinks as √n; it is computed from n, not assumed |
| `--grain` ends | variance at fog and 2.5 log units past the shoulder | a Poisson tail on flipped sites: λ = nN(2.5e-7 + 2^-24 + c̃), where 2.5e-7 is the float resolution of c near 0 or 1 (softplus difference at ULP(5.7)/L) and 2^-24 the draw's threshold; allowed (λ + 5√λ + 5) sites' worth | scales with n, derived |
| `--grain` peak | which interior field has the largest variance | exact: the argmax must be the c = 0.5 field | none |
| `--leak` line | density added per half-stop rung, both ends ≥ 1 log unit inside the bends | **[γ·step(1 − shortfall), γ·step] ± 2 read** — the same derivative bound as `--curve` | the probe is column 0, half a pixel from the edge: its exposure is computed from the raster, so x is exact at any raster |
| `--leak` saturation | increment 1+ log units past the shoulder; total | increment ≤ γ·step·e^{−k(x − shoulder)} + 2 read; total ≤ γL + 2 read | none |
| `--leak` warm | R > G > B at the edge | gaps > 1e-4, three orders above `--mask`'s neutral bound | none |
| `--cross` direction | R > G > B at every unclipped step of a fine wedge | each gap > 16 ULP relative + 8 ULP absolute | ≥ 10 unclipped steps required |
| `--cross` missing mask | (profile_b − profile_r) − (D_b − D_r) from the Negative view, per step | positive at the first step, smaller at the last, never rising by more than 2 read + 4 ULP | none |
| `--cross` no mask, steep | cross orange vs C-41 orange; slopes | ratios (< 0.25; > 1.5×): the model gives 0.04 and 2.1×, so these are coarse by design — they say *which*, not *how much* | none |
| `--rebate` holes | Negative-view transmittance at hole centres | **4 ULP of 1**: `exp2(0)` may be 3 ULP off | hole centres come from the geometry in mm, ≥ 5 px inside a hole at 180 rows |
| `--rebate` hole size | each probed hole's length along the strip and across it: the hole fraction, from blue transmittance against the border's, summed along its centre row to the midpoints with its neighbours and down its centre column between the print band and the picture | **1e-3 mm** of KS's published 0.078 × 0.110 in: the model rounds 1.9812 to 1.981 (measured 2.0e-4); an edge is an analytic ramp a pixel wide, so its sum is exact to float | the windows come from the geometry at each raster; a hole that ran into the band or the picture would be cut short and fail |
| `--rebate` border | border density vs unexposed picture density, same frame | **2 read**; measured 0 | none |
| `--rebate` positive | holes and border exactly 0; print > 0.25 | **exact 0**: `expand()` returns 0 for p ≤ 0 by construction, sRGB-encode(0) = 0, and Mix = 1 skips `mix()`. Print: 0.84 at 180 rows, 1.0 at 720 — sub-pixel glyphs at 180 average down, which is why the floor is a quarter | the print band's rows are chosen from the geometry at each raster |
| `--seed` | bit equality; fraction differing | **exact**: a pure function of integers; > 50% differ for another seed or frame (93% measured) | the cross-raster comparison is part of the check: cells are counted from the top-left pixel |
| `--resize` | fraction of the way the levels moved in one frame after a resize | **1e-4** on α = 0.0645: each component is prev + (meas − prev)α, a few ULP of values ≤ 3 over a gap required to be ≥ 0.05 | the check resizes to twice whatever raster it is given |
| `--clock` (v0.3.2) | fraction of the gap the levels close on every frame, the wall-clock frames, the switch frame and after, with a host in ms and then in s, an hour in, no unit declared | **1e-4** on α, as `--resize` (a gap ≥ 0.02 here); v0.3.1 moved 0.632 on the switch frame | the levels are 2 × 1 whatever the raster; clock arithmetic, not pixels |
| `--glstate` (v0.3.2) | every item of a dirtied host's state after InitGL and frames, and the picture under that host against a clean one | **exact**: state is equal or it is not; v0.3.1 left 10 items changed and 188,036 values differed | this driver only; state is API, not raster |
| `--construct` (v0.3.2) | the first of 50 constructions in a fresh process; whether a log folder exists before InitGL; the log after it | first **< 1 ms** (25 µs measured; v0.3.1 3.4–5.6 ms), no folder, "plugin loaded" in a folder with a quote in its name | none; GL only for the InitGL at the end |
| `--alloc` (v0.3.2) | heap allocations on this thread inside ProcessOpenGL over 40 steady frames | **0**, exact (v0.3.1: 80) | any raster |
| repeat (verify.sh, v0.3.2) | 40 frames drawn once against `--repeat 3` | `cmp`, byte for byte; frame 39 must differ from 40, or the comparison could see nothing | 320×180 |

Deliberately NOT relied on: exact cancellation of the mask against the profile
(`--mask` bounds the difference), `pow(1, x) == 1` (white is tested within 1e-5,
not for equality), `mix(a, b, 1) == b` (the scan returns early at Mix 1), and
implicit derivatives in non-uniform control flow (`textureGrad`).

What might still differ on another rasteriser: the 4-tap scene reduction and the
edge print's mip selection are filtered, so a software rasteriser's `texture()` may
round differently — no check reads the scene through a film format except
`--rebate`, which uses a black scene and a lower bound on the print. The grain hash
is integer arithmetic and must agree bit for bit on any conforming driver.

### The negative controls

`rbtest --negative` runs twelve, and `--perturb BITS` runs any check verbosely
against one. Each perturbs the *plugin's* model — a `Perturb` bit the shipped
plugin carries at zero, or a real control — never the harness's expectation.
v0.3.2's `--clock`, `--glstate`, `--construct` and `--alloc` have no `Perturb` bit
and are not among the twelve: their wrong model is v0.3.1's code, which fails each of
them (the numbers above), and verify.sh's repeat step carries its own control.

| perturbation | what fails, measured at 320×180 |
| --- | --- |
| γ × 0.9 in the shader | `--curve`: slope 0.5215 against a band of 0.5789–0.5800 |
| push raising γ at half the stated rate | `--push`: γ × 1.075 against 1.150 ± 0.002 |
| Mask On off (the spec's) | `--mask` |
| couplers never consumed (the mask present, cancelling nothing) | `--mask` |
| grain variance ∝ c instead of c(1 − c) | `--grain`: variance 5.4e-2 at c = 0.7 against 1.6e-2; the peak moves to c = 0.85 |
| the leak added as coverage after the curve | `--leak`: straight-line increments wrong, total 2.26 > γL = 1.57 |
| the leak's spectrum reversed | `--leak` warm: R 0.17 < B 0.69 |
| the scanner expecting no mask under C-41 | `--cross`: 16 of 16 unclipped steps fail R > G > B (the perturbed model puts blue highest) |
| opaque sprocket holes | `--rebate`: holes transmit 0.07 |
| sprocket holes turned through 90°, as v0.3.0 and earlier drew them | `--rebate` hole size: 2.7940 along × 1.9810 across, 0.81 mm out; nothing else in `--rebate` notices |
| the seed left out of the hash | `--seed`: another seed differs in 0 values |
| a resize that re-primes the levels | `--resize`: the levels move 1.0 of the way, not 0.0645 |

### The mutation

One character of the shipped GLSL, on a clean committed tree: in `channelDensity`,
`vec3( Capacity ) - a` → `vec3( Capacity ) + a` (the mask growing with the dye
instead of being consumed by it). Caught by `--curve`, `--push`, `--mask`,
`--grain`, `--leak` and `--rebate`. `--cross` passed, correctly — reversal film has
no couplers, so the line never runs — and so did `--seed` and `--resize`, which do
not depend on the dyes. Reverted with `git checkout source/Shaders.cpp`; the tree was
clean before and after.

---

## Decisions taken without asking

- **Manual scan by default** (see the trap). Black Point 0.05 and White Point 1.25
  density above the profile's base: seven stops of scene between them at γ 0.58.
- **The scanner's manual profile is the stock's fresh C-41 profile, masked,
  whatever the film really is.** That is what makes a cross-process scan warm and an
  expired roll's shadows blue, and it is what a lab does when it runs a roll as
  C-41. Under E-6 the profile is an unmasked slide's.
- **Process × stock.** The emulsion is reversal if the stock is (Slide 100) or the
  Process is Cross; the chemistry is E-6 or C-41. So Slide 100 in C-41 *is*
  cross-processing (identical to Cross), a negative stock in E-6 is a flat positive
  that keeps its orange mask (reverse cross-processing), and Mask On only matters
  for a negative emulsion.
- **The spec's "cyan/yellow shift".** The model gives a negative with no orange
  (cool against the orange the scanner expects) and a positive that goes warm, most
  in the shadows. `--cross` checks the direction the model predicts; this reading
  of the spec's phrase is mine.
- **Push is development only.** γ × (1 + 0.15 p) and fog + 0.03 p; the camera's
  under-exposure that usually goes with a push is `Exposure`'s job.
- **Grain changes at 24 fps of host time** (film runs at 24), from `floor(now × 24)`
  in double. Cells are output pixels, counted from the top-left.
- **Grain Amount scales the physical deviation**, 1 being the full binomial
  fluctuation; the default 0.35 because the physical figure at N = 32 is heavier
  than most operators want.
- **Auto levels** are the least and most dense 64×36 block means of the picture area
  (not pixels, so a specular highlight does not set white), smoothed with τ =
  0.25 s, primed on the first frame and whenever Auto Levels is switched on, not on
  a resize.
- **The leak** runs from 4 stops under to 10 stops over mid grey at its edge, falls
  off exponentially over Leak Spread frame heights, with a gentle lateral bump
  centred on the edge; Warmth 1 is (1, 0.30, 0.06) on the red, green and blue layers.
- **The rebate:** the film's width fills the output's height; one frame, the rest of
  the strip unexposed; the scene centre-cropped to the gate. 35 mm has KS
  perforations, as 135 does, 2.794 mm across the strip by 1.981 mm along it, and two
  print lines in the margins outside the holes, where 135 carries them: the 0.7 mm
  between the holes and the picture is too narrow for a 1 mm line. 6x6 has a stock
  code and no frame numbers (120 carries them on the backing paper).
- **Output alpha is 1** where the scan is shown: film is opaque.
- **No factory presets, and no Preset control.** The Stock menu is the preset list
  the spec asked for, described by parameters in `Model.cpp`. From v0.3.2 Resolume's
  own preset menu has six Arena-only presets (below); with no Preset control there
  is no table for them to mirror.
- **Test hooks live in the shipped plugin** (the `Perturb` bits, in the shader and in
  `Develop`/`ScannerProfile`), always zero: the negative controls must perturb the
  plugin's model, not the harness's expectation.
- **Shaders are assembled at run time** from one model library, and verify.sh
  compiles what `rbtest --dump-shaders` writes, which is the plugin's own strings.
- **The OpenFX build** (2026-10-03):
  - **Auto Levels measures every frame on its own.** The FFGL smoothing integrates
    over frames in host order, and an OFX host renders out of order and
    concurrently. `MeasureLevels` is the FFGL build's priming measurement and no
    more; the plugin description says the smoothing is absent. Not faked with
    temporal clip access: τ = 0.25 s would need some 25 earlier frames' film passes
    per output frame, for a control that is off by default.
  - **Grain's film frame from timeline time**, `floor( t / fps × 24 + 1e-6 )`, the
    FFGL formula with seconds = frames / the clip's frame rate.
  - **Fusion reports the frame rate on the effect but not on its clips.**
    `framesPerSecond` asks the output clip, the source clip and the effect, each in
    its own try, so in Fusion the grain follows the effect's rate, the timeline's.
    Only a host that reports none anywhere gets the fallback, 24, Resolve's default
    timeline rate; under it the grain advances one film frame per timeline frame,
    whatever the real rate. The plugin description says so.
  - **Grain cell × render scale**, so a proxy render point-samples the full render's
    grain. Everything else is already in film millimetres of the output's height.
  - **Premultiplied colour is the scene** (transparent is no light), as macroblock's
    marshalling; the scan is opaque and Mix blends premultiplied.
  - **The same 0..1 sliders as the FFGL build**, the fleet's convention, with the
    units in the hints. Script names camelCase (`exposure`, `maskOn`,
    `grainSeed`…); groups are `<label>Group` (`processGroup`), never the label,
    because the group "Process" and the choice `process` would otherwise differ by
    case alone.
  - **Encoding (sRGB / Linear), OpenFX only** (2026-10-04, at Allan's request,
    closing the open question). Resolume only ever hands over display-encoded
    picture, so the FFGL build has no such control and the inspectors now differ by
    one group, Colour, after Frame. Linear skips the film's decode and the scan's
    encode inside the CPU passes (`render::Uniforms::linearClip`) rather than
    converting around them in the marshalling: white stays exactly 1 and holes
    exactly 0, Linear is cheaper than sRGB, Mix blends the clip's own (linear)
    values, and the film formats' gate reduction averages light. The price is one
    branch the GLSL lacks, so `--cpu` cannot see it; `--linear` holds it to the
    sRGB path instead. The scan's linear output is clamped to 0..1 exactly as the
    encode clamps it, so the two paths differ by the encode and nothing else. It
    changes the transfer curve, not the primaries. Script name `encoding`, options
    in that order, sRGB the default, so every project saved before it renders as
    it did.
- **The browser demo** (2026-09-24): the whole CPU half is ported rather than a
  subset, because every number the shaders get comes from it; the integer controls
  are full dropdowns; the page's presets are the user guide's walk and labelled as
  the page's; the default clip is the synthetic scene, with Ramps and steps second
  for reading the curve and the grain; `showBackdrop` is off because film is opaque.

---

## What is actually verified, and what is assumed

### Verified by measurement, on an M4 Max running macOS 26.4.1 (2026-09-23)

Every number is `tools/verify.sh` on this machine against a fresh universal Release
build, at 320×180 and 1280×720, with the same checks passing at 1920×1080, 640×480
and 333×187 by hand.

- **Curve.** For Fine 100, Portrait 400 and Grain 800, all three channels: slope
  0.61945 / 0.57948 / 0.59946 against γ 0.62 / 0.58 / 0.60, inside the derived
  bands; toe and shoulder 1.2e-3 log units from where the curve says, tolerance 2.3e-3.
- **Push.** γ × 1.15000 and fog +0.030000 in every channel.
- **Mask.** Worst chroma 1.1e-6 over 24 unclipped steps, 0.08 of its bound.
- **Grain.** Every field in every channel inside its 5σ interval (e.g. c = 0.5:
  1.9158e-2 against 1.9159e-2 ± 1.4e-4 at 921,600 samples); the ends ~1e-21; the
  peak at c = 0.5.
- **Leak.** 0.08723 per half-stop on the straight line against γ·log₁₀√2 = 0.08732
  (band from 0.08718); 1e-5 by 1.6 log units past the shoulder; total 1.5660 = γL;
  R 0.69 > G 0.30 > B 0.17 at the edge.
- **Cross.** 22 of 22 unclipped steps R > G > B; missing mask 0.769 → 0.003,
  never rising; orange 0.033 against 0.802; slope 1.231 against 0.580.
- **Rebate.** Holes 1 − 1.4e-7, each 1.9810 × 2.7940 mm along × across, 2.0e-4 from
  KS; border = unexposed picture exactly; positive holes and border exactly 0; print
  0.84 (180 rows) / 1.00 (720 rows); print off, exactly 0. (Re-measured 2026-10-13
  when the holes were turned the right way up and the print moved outside them.)
- **Seed.** Bit-identical repeats; 93% differ for another seed or frame; 320×180
  bit-identical to the corner of 640×360 and 1280×720.
- **Resize.** 0.064493 of the way against α = 0.064493, all six level components.
- **Negative controls.** All twelve fail their check.
- **Mutation.** Caught by six checks (above).
- **No dead controls**, all 22, with the four About buttons skipped.
- **Every shader compiles** through `glslc`, as the plugin assembles it.
- **`--pipe`** returns exactly two frames for two and a half, and refuses an unknown cue.
- **The bundle** is universal, exports `_plugMain`, carries `com.stoatworks.ffgl.rebate`,
  ad-hoc signs, and `oxbow` reports `SW Rebate` / `RB01` / `effect` and renders 120
  frames through `plugMain`.
- **Render cost** at the defaults, best of three runs of 60 frames after a warm-up,
  `glFinish` both sides, on a shared GPU:

  | | ms/frame | % of a 60fps frame |
  | --- | --- | --- |
  | 1280×720 | 0.20 | 1.2% |
  | 1920×1080 | 0.33 | 2.0% |
  | 2560×1440 | 0.54 | 3.2% |
  | 3840×2160 | 1.19 | 7.2% |

  Auto Levels adds the block reduction: 1.85 ms at 4K in a separate run of the dev
  build. Before the mip-chain trap was found the 4K figure was 12.3 ms.

### Added for v0.3.2, on the same machine

- **`tools/verify.sh` passes**, with `clock glstate alloc` in both rasters' physics
  steps and the new construct, repeat and Arena presets steps: "all checks passed" in 18
  steps. From the worktree, oxbow, ofxprobe and the `--quirks fusion` host skipped (none
  built beside it), so v0.3.2's OpenFX bundle has not been through ofxprobe.
- **Clock.** Every frame, the switch frame included, closes α of the gap within 1e-4
  (v0.3.1: 0.632 at frame 4).
- **GL state.** Nothing of a dirtied host's state changed and no value of the
  picture differs from a clean host's (v0.3.1: 10 items, 188,036 values).
- **Constructor.** The first of 50 about 25 µs, no folder, the log in a quoted
  folder after InitGL (v0.3.1: 3.4–5.6 ms, and no log through that folder).
- **Allocations.** 0 in 40 steady frames (v0.3.1: 80).
- **Repeats.** 40 frames at `--repeat 3` byte-identical to drawn once.
- **In Resolume Arena 7.29 on macOS:** Rebate loaded, and every one of the six Arena
  presets is listed and recalls exactly through the REST API (`arena_presets.py
  check`). Each was drawn there as a still on a test picture (`arena_presets.py
  shots`); none was checked moving, and nothing else was checked in Arena.

### The OpenFX build, measured 2026-10-03 on the same machine

- **`rbtest --cpu`**, 16 settings, at 320×180, 640×360, 1280×720 and 1920×1080, the
  CPU filter matched to the measured GL filter: outside the edge print the 99.9th
  percentile of |GPU − CPU| is ≤ 0.0002 of an 8-bit step and ≤ 39 pixels per
  million differ by more than half a step (4 at 1080p); the magnified edge print
  ≤ 0.13 step at the 99.9th percentile; as built (float filter) ≤ 0.1% of pixels.
  Also passes on Apple's software renderer (12-bit) at 320×180 and 640×360, ≤ 97
  per million. The control (Portrait 400 against Fine 100) fails at 40%.
- **Through a host**: ofxhost (resolume-ofx-bridge's ofxprobe with `--in`,
  `--time`, `--batch`, built in scratch for this port) renders a hard-edged
  1920×1080 card through the universal bundle **byte-identically** to
  `rbtest --pipe --engine cpu` at fifteen settings. Against the FFGL plugin through
  `rbtest --pipe`: Full differs in 12 and 127 pixels of 2,073,600 (five of them by
  more than 1/255: grain); the film formats in 0.19–0.72%, worst 18/255 at the
  default grain and 53/255 at Grain Amount 1 — the GPU's filter weights, as the
  harness's 8-bit-matched CPU render (0.001–0.03%) shows. The control differs at
  39%. Frame 9 is byte-identical alone, after 0–8 and after out-of-order renders;
  float and 8-bit renders are byte-identical after rounding.
- **The test host's Fusion quirk** (2026-10-04): under `--quirks fusion`, stricter
  than Fusion (no FrameRate on the effect, where Fusion reports one, or on any clip;
  FrameRange [0, 0]; no Unmapped pair; no render-status args), the 66c72b4 build
  fails with `kOfxStatErrMissingHostFeature`; the guarded build renders,
  byte-identical to a 24 fps host at frame 50 with Grain Amount 1 and unchanged
  when the host's unreported rate is 30. Frames 0 and 1 grain differently under the
  quirk (one film frame per timeline frame) where a 25 fps host grains them alike.
  Every normal-host result above is unchanged.
- **In a real Resolve** (2026-10-04, by the lead): Resolve Studio 21.1 on macOS, the
  bundle as a Fusion tool at the default controls. It renders, and six frames
  rendered out of Resolve match the test host's renders of the same frames at
  24 fps in every pixel but one, off by 1/255. Only as a Fusion tool, and only at
  the defaults.
- **Encoding: Linear** (2026-10-04). `rbtest --linear` at 320×180 and 1280×720:
  the same frame as an sRGB clip and as that clip decoded to light by the film's
  own decode. In Full, at seven settings (both Views, both scans, every Process, a
  leak, Grain Amount 1, a float wedge reaching ~35 in light), the Linear output
  re-encoded is bit-identical to the sRGB output in every channel; Mix 0.5 is the
  clip blended with the scan to one ULP; 35 mm and 6x6 on a flat grey with no grain
  are bit-identical too (allowed 1e-5), holes exactly 0 on both. The control (the
  linear clip with the switch off) differs in 73% of channels. `verify.sh` sets
  `encoding` through ofxprobe: Linear's mean is 40.1 against sRGB's 46.4 on a
  black-and-white card, as an unencoded output must be. **In Resolve Studio 21.1**,
  as a Fusion tool at Full with no grain on a 640×360 card: Rebate at sRGB against
  Custom Tools converting to linear (the sRGB formula; Fusion's `pow()` renders
  black there, `^` works), Rebate at Linear and back: 230,395 of 230,400 pixels
  identical, five off by 1/255. Linear on the unconverted clip differs at 98%.
- **Cost**: `render::Apply` at 1920×1080, ~29–30 ms on 16 threads, ~250 ms on one;
  ~40 ms in ofxhost, which uses 8.
- **The bundle** is universal, exports `OfxGetPlugin`, its plist names its binary,
  it ad-hoc signs (verify.sh).

### Assumed, or not done

- ☠️ **In Resolume on macOS, only the presets.** v0.3.2 loaded in Arena 7.29 and its
  six presets were listed, recalled exactly and drawn as stills through the REST API.
  Nothing was watched moving there; the repeat behaviour, the clock fix,
  `HostGLState`, the quiet constructor and the allocation-free frame are proven by the
  harness against what Arena 7.29 does, not watched in Arena. Everything numeric was
  compiled, rendered and measured offline against the real plugin class in a headless
  CGL context, plus an `oxbow` load. On Windows, v0.1.0's CI build passed the fleet
  Arena gate 9 of 9 in Arena 7.27.1 on llvmpipe (2026-09-24): it loads, registers as
  `SW Rebate` / `RB01` / effect, all 28 host controls match the declaration, it
  renders and the log is clean. 22 controls moved the picture (7 under a
  precondition); Grain Seed read inconclusive. v0.3.2 on Windows: loads, registers and renders in Arena 7.27.1 on win-lab (Mesa llvmpipe) with every control as declared, 22 controls move the picture (Grain Seed inconclusive, as before), and all 6 presets are listed and recall exactly.
- **Never seen on camera footage.** The pictures so far are the synthetic test card and
  Resolume's bundled demo clips (CG loops, put through `rbtest --pipe` for the project
  video). The look of skin, foliage and night exteriors through this model is unjudged, and the
  constants (crossover, impurities, stock γs, age fog, grain N) were chosen by
  reasoning and by eye on the card, not fitted to any real stock.
- **The clock-unit voting** is readout's, which has met Arena. This plugin has met
  Arena in the Windows gate and in the macOS presets check, neither of which checks
  the clock; `--clock` (v0.3.2) drives the vote with a millisecond host an hour in.
- **Windows has only met a software renderer.** CI builds it on GitHub, and Arena on
  win-lab's llvmpipe is the one host it has run in; that says nothing about a GPU or
  about speed.
- **Not verified at 4K**, only benchmarked there.
- **The film formats' scene reduction** (four bilinear taps) is unmeasured beyond the
  sweep; at reductions over 2× it would alias. The formats reduce by at most ~1.6×.
- **E-6 through a manual scan** uses the same Black/White Point controls, which are
  scaled for a negative's density range; Auto Levels suits E-6 better.
- ☠️ **The OpenFX build has been in one real OFX host**: Resolve Studio 21.1 on
  macOS, as a Fusion tool, at the defaults and for Encoding (above). Never Vegas,
  Nuke or Natron, never Resolve's Color page, and Linear never in a host whose
  working space is linear by itself.
  Otherwise ofxhost is all it has met: it renders at scale 1, never tiles, hands
  over 8-bit or float RGBA, premultiplied; 16-bit, RGB-only and unpremultiplied
  clips and reduced render scales are handled in the code and unexercised there
  (what Resolve handed over was not checked). The
  Windows build is compiled by CI and has never run; the Linux build is loaded by a
  Rocky 8 dlopen test in CI and has never rendered.
- **The browser demo's CPU half is a port that nothing checks** — see below.
- **`StoatworksAbout.h` and `ATTRIBUTIONS.md` are generated** by stoatworks-backend's
  `sync-about.py` and `sync-attributions.py` from the website's projects.json and the
  attribution master lists. Edit those, not these files; the next sync overwrites them.
- **Nothing has been through a show.**

---

## The browser demo

`demo/` is the page at **rebate-demo.stoatworks-labs.com** (Worker `rebate-demo`,
`wrangler.toml`, `cf-run npx wrangler deploy`, no build step). Built 2026-09-24 from
`specs/DEMO-BRIEF.md`, on rosette's and galvo's pattern.

**What runs for real:** the five passes. `plugin.js` carries `kVertexBody`, `kModel`
and the five pass bodies verbatim, plus `kVersion`, and assembles them exactly as
`Shaders.cpp`'s `assemble()` does. `check_shaders.py` compares every piece character
for character, checks each pass is assembled from the same body with or without the
model on both sides, and compares the 5x7 glyph table row for row with `Font.cpp`.
The buffers are the plugin's: an RGBA32F film, a ≤ 64×36 RGBA32F block grid, two
2×1 RGBA32F level buffers ping-ponged and never reallocated, an R8 mipmapped edge
print read with `textureGrad`.

**What is a port, checked by nobody but a reader:** `Model.cpp` (the stocks,
`Develop`, `ScannerProfile`, `Inverts`, `UnwantedSum`, the constants in `Model.h`),
`Controls.cpp` (every conversion, plus the inverses the constructor's defaults go
through), `Frame.cpp` (`Compute`, `BuildText`, `drawLabel`, the centre crop) and
the per-frame arithmetic — since 2026-10-03 in `render::Prepare` (speed and age
fog per layer, the edge print's exposure, leak weights, the grain frame), with the
levels' α and when they are primed still in `Rebate::ProcessOpenGL`.
`std::lround` is ported as half-away-from-zero, not `Math.round`. Change any of
those files and change `plugin.js` by hand. One spot check was made when it
was built: the unexposed rebate in `View: Negative` reads (175, 108, 74) on the page
and in `docs/negative.png` from `rbtest` — identical, which exercises the base, the
mask, the fog, the curve and the sRGB encode together. That is a single sample, not
a harness.

**What is different, each said on the page as well:**

- **The clock** is the page's transport, handed straight over: no seconds/millis
  voting. The grain still changes at 24 film frames a second of it and freezes when
  paused; the levels' step is still clamped at 0.25 s.
- **Grain Seed and Frame Number** (`FF_TYPE_INTEGER`) are dropdowns listing every
  value, 0–999 and 0–99, because the kit has no integer control. Every value is
  reachable, so nothing was thinned (galvo had to thin Trace Size; this did not).
- **The scene copy** is RGBA32F with a linear filter, which WebGL2 allows only with
  `OES_texture_float_linear`. Where that is missing the page uses RGBA16F for that
  one buffer and the disclosure says which this browser got.
- **The clips are 8-bit**, so the HDR headroom the float copy exists for cannot be
  shown.
- **The About block is absent**; the `Perturb` hooks are held at 0, as shipped.
- **The Presets menu is the page's own**, labelled "Guide: …": the user guide's
  "Start here" walk, one click per step. The plugin's six Arena presets (v0.3.2) are
  Resolume's menu, not a control, and the page doesn't carry them.
- **The edge print's key is asked first** (v0.3.2): `keyOf` is `frame::KeyOf`, so
  `uploadText` builds the strip only when what it says changes, as the plugin does.
- **No audio caveat** — Rebate has no audio path.

**Deploying:** `.github/workflows/deploy.yml` redeploys the page on a push to main
(since 8facde7). While the Actions quota blocks private-repo runs, deploy by hand
with `cf-run npx wrangler deploy` and verify by content either way. Rebate is on
`stoatworks-backend/resolume-demo/sync.sh`'s repo list (since bf8dbf1), so
`demo/vendor/` is refreshed by the sync and `sync.sh --check` sees it.

---

## Arena-native presets (v0.3.2)

Six presets in Resolume's own preset menu, written by the fleet kit
(`~/Projects/infrastructure/stoatworks-backend/resolume-presets/`): Fine 100 Clean,
Pushed 800, Expired Roll, Cross-Processed, Warm Leak and Orange Negative. Rebate has
no Preset control, so all six are Arena-only and there is no table to generate them
from: **`presets/arena.json` is written by hand.** Ledger `RB01`.

- **Edit `presets/arena.json`, then run**
  `python3 ~/Projects/infrastructure/stoatworks-backend/resolume-presets/arena_presets.py build <worktree>`,
  which writes `presets/arena/Video Effects/SW Rebate/*.xml`. `cmake/ArenaPresets.cmake`
  (`arena_presets_embed(rebate_core … RB01)`) compiles that XML into the FFGL plugin;
  the OpenFX build links none of it. Commit the JSON and the XML together: the build
  only embeds the XML. verify.sh's "Arena presets" step runs `build . --check`, and
  skips loudly when the kit is missing (`ARENA_PRESETS_KIT` overrides the path).
- **Values are the sliders' 0..1**, which is what Arena stores; `Controls.cpp` says what they mean:
  Exposure 0.416667 is −1 stop, Push 0.75 is +2, Grain Size 0.333333 is 2 px,
  0.194988 the default 1.5 px, Leak Amount 0.571429 is four stops over mid grey,
  Leak Spread 0.768622 is half a frame height. Choices are written by option NAME
  (`"Stock": "Grain 800"`), looked up in `presets/arena-schema.json`, never by position.
- **Every control not in `keep` is written**, at its default when the preset names
  no value, so a preset resets what it does not mention (Warm Leak's leak goes when
  another is picked). That is what keeps Auto Levels off and the scan manual in all six.
- **`keep` (no preset touches them):** Format (the operator's framing), Edge Text On
  and Frame Number (what the strip says), Grain Seed (the grain's identity per layer),
  Leak Edge (where the leak comes from, a framing choice), Mix and Arena's Opacity.
  The About block is text and buttons: never carried.
- **Against a running Arena:** `arena_presets.py harvest <worktree>` re-reads the
  control list into `presets/arena-schema.json` (redo it when a control changes);
  `check` and `shots` need Arena restarted on the new build, because it reads the
  preset folder once, at startup.
- **The install:** the constructor calls `installBundled` once per process, only
  inside Arena or Avenue. It replaces only a preset it wrote and the user hasn't
  edited, and never deletes one, so a renamed or dropped preset stays on users' disks:
  keep names stable once shipped. `STOATWORKS_ARENA_PRESETS=off` stops it.
  `source/ArenaPresets.{h,cpp}` and `cmake/ArenaPresets.cmake` are vendored by the
  kit's `sync.sh`: fix the master, never here.
- **Names are file names.** Arena drops commas from a listed name; "Cross-Processed"
  keeps its hyphen.

---

## Open questions

- **Should grain be in film units?** Per output pixel it is raster-exact and cheap,
  but a 35 mm frame at 720p and at 4K then has different grain relative to the
  picture. Film-unit cells would need averaging below a pixel, which changes the
  variance law the check measures (by the number of cells per pixel — also closed
  form).
- **Should Auto Levels clip a percentage** rather than take block extremes? Block
  means are already robust to a specular pixel; a percentile would be more like a
  lab scanner and costs a histogram.
- **Is the manual default right for a VJ?** It makes every control honest, but a
  badly exposed clip stays badly exposed. A factory preset with Auto Levels on
  might be the friendlier way in.
- **The spec's cyan/yellow wording** — see the decision above.
- **Neighbouring frames on the strip** are unexposed; showing the previous and next
  frame (the same clip, a frame apart) would look more like a contact strip.

---

## Siblings

- **pitch** — the harness, verify and CI shape, the negative controls, the
  `--pipe` contract (and its later fix for a failed render or a closed stdout).
- **rosette** — a subtractive model done in densities, multiplicative inks.
- **plumbicon** — a photochemical-style response with a tolerance table per check.
- **regauss** — grouped controls.
- **tinsel** — `PassBuffer`, `sweep.py`, and the fleet's trap list.
- **graticule** — the 5x7 font, used here for the edge print.
- **oxbow** — `oxbow probe` and `oxbow selftest` are what load this bundle as a host.
