#!/usr/bin/env bash
#
# Everything that can be checked without a host, in one go, in the order that
# fails fastest.
#
#   tools/verify.sh
#
# Each check answers a question none of the others can:
#
#   build         a FRESH universal Release build. Not the dev build: CMake
#                 latches the architecture list at the first target, so the
#                 only build worth measuring is one configured from nothing.
#   shaders       does every shader compile, through a real GLSL compiler,
#                 before a host has to find out. The shaders are assembled at
#                 run time from one model library, so the text compiled here is
#                 what `rbtest --dump-shaders` writes: the exact strings the
#                 plugin hands the driver.
#   demo          the browser demo's copies of those shaders, and of the
#                 glyph table, are still the plugin's, character for
#                 character. demo/plugin.js necessarily holds a second copy of
#                 every shader, and two copies drift quietly: the plugin keeps
#                 working, the page keeps working, and they stop being the same
#                 effect. Nothing else in this file looks at the page at all.
#   physics       every harness check, at TWO rasters: 320x180, which is what
#                 CI renders at, and 1280x720. A check that holds at one raster
#                 was fitted to it. Each is measured out of the picture:
#                   --curve     the straight line's slope is gamma; it meets
#                               fog at the toe and Dmax at the shoulder
#                   --push      one stop: gamma x 1.15, fog + 0.03
#                   --mask      C-41 with the mask inverts neutral to neutral
#                   --grain     variance c(1-c)/N, peak at 0.5, zero at ends
#                   --leak      follows the curve, saturates, is warm
#                   --cross     reversal film in C-41 scans warm, as predicted
#                   --rebate    holes KS-sized and black, border unexposed, print lighter
#                   --seed      grain bit-identical for a seed, at any raster
#                   --resize    the scanner's levels survive a resize
#                   --clock     a host in milliseconds, as Resolume: the unit
#                               voting decides it, and the frame the host's
#                               clock takes over from the wall clock steps
#                               the levels by one frame, not 0.25 s
#                   --glstate   the host's GL state comes back as it was, and
#                               none of it (blend, scissor, cull, an unpack
#                               buffer) reaches the passes
#                   --alloc     a steady frame allocates nothing on the heap
#                   --negative  every one of those FAILS on a perturbed model
#                   --cpu       the OpenFX build's CPU copy of the passes
#                               agrees with the shaders, and a control fails
#                   --linear    the OpenFX build's Encoding: Linear is the
#                               sRGB path without its decode and encode
#   construct     a constructor takes microseconds and touches no file: the
#                 log folder is InitGL's job, made with mkdir(2). Once with a
#                 quote in the folder's name (a shell-quoted mkdir fails on it)
#                 and once without (the old constructor made it).
#   repeat        Resolume draws each instant two or more times (preview,
#                 output, thumbnails) at the same host time: every frame drawn
#                 three times must give the same picture, byte for byte, as
#                 drawn once.
#   sweep         does every control change the picture. A GLSL uniform whose
#                 name does not match the C++ is ignored without a word.
#   bench         the render cost, for the record. Not pass/fail.
#   registration  does the bundle contain a plugin at all -- a file-scope
#                 CFFGLPluginInfo nothing names, which a linker may drop while
#                 still producing a bundle that loads and exports plugMain.
#   lipo          is the build really universal.
#   plist         does CFBundleExecutable name the binary that is on disk.
#   codesign      the exact command the release job runs, against a copy.
#   oxbow         a real FFGL host loads the bundle and reports the name, id
#                 and type it sees -- the name field is not null-terminated
#                 and a host truncates silently past 16 characters.
#   openfx        the OpenFX bundle: CFBundleExecutable names the binary on
#                 disk (a plist copied from another repo passes everything
#                 until codesign at release), it exports OfxGetPlugin, it is
#                 universal, it ad-hoc signs, and ofxprobe loads it as
#                 com.stoatworks.rebate and renders a frame that is not its
#                 input.
#   fusion        Resolve's Fusion page reports no frame rate on its clips
#                 (only on the effect), and the OFX Support library THROWS on
#                 a missing property: a test host with `--quirks fusion`,
#                 which withholds the effect's rate too, must get a render,
#                 and the same frame as a 24 fps host. Needs that host
#                 (OFXHOST=...); skips cleanly without it.
#
set -uo pipefail

cd "$(dirname "$0")/.."

# resolume-ofx-bridge, for ofxprobe. It sits beside this repo's checkout --
# and from a git worktree `..` is the worktrees folder, not Projects/resolume,
# so the main checkout is found through git's common dir as well.
# REBATE_BRIDGE overrides both, and OFXPROBE the probe itself.
BRIDGE="${REBATE_BRIDGE:-}"
if [ -z "$BRIDGE" ]; then
	for candidate in "../resolume-ofx-bridge" \
	                 "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)")/../resolume-ofx-bridge"; do
		if [ -d "$candidate/build" ]; then
			BRIDGE="$candidate"
			break
		fi
	done
fi
BRIDGE="${BRIDGE:-../resolume-ofx-bridge}"

# oxbow, the FFGL test host. It sits beside this repo's checkout -- and from
# a git worktree `..` is the worktrees folder, not Projects/resolume, so the
# main checkout is found through git's common dir as well. OXBOW names the
# binary outright.
OXBOW_REPO=""
for candidate in "../oxbow" \
                 "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)")/../oxbow"; do
	if [ -d "$candidate/build" ]; then
		OXBOW_REPO="$candidate"
		break
	fi
done
OXBOW_REPO="${OXBOW_REPO:-../oxbow}"

BUILD="${BUILD:-build-universal}"
failures=0

step() { printf '\n\033[1m== %s\033[0m\n' "$1"; }
pass() { printf '   \033[32mok\033[0m   %s\n' "$1"; }
fail() { printf '   \033[31mFAIL\033[0m %s\n' "$1"; failures=$(( failures + 1 )); }

step "build (fresh universal Release, $BUILD)"
rm -rf "$BUILD"
if cmake -B "$BUILD" -DCMAKE_BUILD_TYPE=Release >/dev/null 2>&1 \
   && cmake --build "$BUILD" --parallel >/dev/null 2>&1; then
	pass "builds"
else
	fail "build failed -- run: cmake -B $BUILD -DCMAKE_BUILD_TYPE=Release && cmake --build $BUILD"
	exit 1
fi

RBTEST="$BUILD/rbtest"

#---------------------------------------------------------------------------
# Every shader, through a real GLSL compiler.
#
# --target-env=opengl4.5 with -fauto-map-locations: glslc targets SPIR-V, which
# demands an explicit layout( location ) on every uniform and varying. Those are
# Vulkan rules and not GLSL ones, and without the flag every shader "fails" for
# reasons that have nothing to do with the code.
#
# glslc is optional -- `brew install shaderc` -- so a machine without it skips
# rather than fails. No shaders at all is a FAILURE: it means the dump broke.
#---------------------------------------------------------------------------
step "shaders"
if ! command -v glslc >/dev/null 2>&1; then
	printf '   skipped: glslc not installed (brew install shaderc)\n'
else
	dir="$( mktemp -d )"
	"$RBTEST" --dump-shaders "$dir" >/dev/null
	n=0; bad=0
	for shader in "$dir"/*.vert "$dir"/*.frag; do
		[ -e "$shader" ] || continue
		n=$(( n + 1 ))
		if ! glslc --target-env=opengl4.5 -fauto-map-locations "$shader" -o /dev/null 2>"$dir/err"; then
			printf '   %s does not compile\n' "$( basename "$shader" )"
			sed "s|$dir/||; s|^|      |" "$dir/err"
			bad=$(( bad + 1 ))
		fi
	done
	rm -rf "$dir"
	if [ "$n" -eq 0 ]; then
		fail "no shaders were dumped"
	elif [ "$bad" -eq 0 ]; then
		pass "all $n shaders compile"
	else
		fail "$bad of $n shaders do not compile"
	fi
fi


#---------------------------------------------------------------------------
# The browser demo's copy of the same GLSL.
#
# `demo/plugin.js` cannot include a C++ file, so it carries its own copy of
# every shader piece, and of Font.cpp's glyph table. This compares the two
# character for character, and checks both sides assemble the five passes the
# same way -- reformatting counts, deliberately, because "it is only
# whitespace" is how a real change gets waved through. It says nothing about the
# demo's PORT of Model.cpp, Controls.cpp and Frame.cpp; only a reader checks
# that.
#---------------------------------------------------------------------------
step "demo: the browser copy of the shaders"
if [ -f demo/tools/check_shaders.py ]; then
	log="$( mktemp )"
	if python3 demo/tools/check_shaders.py >"$log" 2>&1; then
		pass "$( tail -1 "$log" )"
	else
		fail "the demo's shaders have drifted from source/ -- copy the C++ across"
		grep -v '^ok' "$log" | sed 's/^/      /'
	fi
	rm -f "$log"

	# The page is one ES module: a syntax error anywhere in it and nothing
	# renders, with no error a reader of the shaders would see. Parsed from
	# stdin as a module on purpose -- `node --check demo/plugin.js` exits 0 on
	# a file that does not parse (node 26.5.1).
	if ! command -v node >/dev/null 2>&1; then
		printf '   skipped: node not installed, so plugin.js was not parsed\n'
	elif err="$( node --input-type=module --check <demo/plugin.js 2>&1 )"; then
		pass "demo/plugin.js parses as an ES module"
	else
		fail "demo/plugin.js does not parse -- the page renders nothing"
		printf '%s\n' "$err" | head -5 | sed 's/^/      /'
	fi
else
	printf '   skipped: no demo/\n'
fi


for size in 320x180 1280x720; do
	step "physics at $size"
	for check in curve push mask grain leak cross rebate seed resize clock glstate alloc negative cpu linear; do
		if out=$("$RBTEST" --$check --size $size 2>&1); then
			pass "rbtest --$check: $( printf '%s\n' "$out" | grep -v '^$' | tail -1 )"
		else
			fail "rbtest --$check at $size"
			printf '%s\n' "$out" | sed 's/^/      /'
		fi
	done
done

#---------------------------------------------------------------------------
# --pipe, in the fleet's frame format. Two and a half frames in must be exactly
# two frames out and a clean exit -- a partial frame is the end of the stream,
# never a frame -- and a cue naming no parameter must be refused rather than
# silently doing nothing to a take.
#---------------------------------------------------------------------------
step "pipe"
frame=$(( 64 * 36 * 4 ))
raw=$( mktemp ); cues=$( mktemp )
head -c $(( frame * 5 / 2 )) /dev/zero > "$raw"
got=$( "$RBTEST" --pipe --size 64x36 < "$raw" 2>/dev/null | wc -c | tr -d ' ' )
status=${PIPESTATUS[0]}
if [ "$status" -eq 0 ] && [ "$got" = "$(( frame * 2 ))" ]; then
	pass "2.5 frames in, exactly 2 frames out, clean exit"
else
	fail "2.5 frames in gave $got bytes out (want $(( frame * 2 ))), exit $status"
fi
# Read from a file, not a pipe: a writer killed by SIGPIPE would fail the
# pipeline whatever rbtest did, and the refusal would pass for the wrong reason.
printf '0 No Such Control 0.5\n' > "$cues"
"$RBTEST" --pipe --size 64x36 --script "$cues" < "$raw" >/dev/null 2>&1
status=$?
if [ "$status" -eq 2 ]; then
	pass "a cue naming no parameter is refused (exit 2)"
else
	fail "a cue naming no parameter gave exit $status, not 2"
fi
# A reader that hangs up early (`| head -c 1`, ffmpeg dying) must end the run
# with exit 1 and a message, not SIGPIPE's silent 141.
head -c $(( frame * 20 )) /dev/zero > "$raw"
"$RBTEST" --pipe --size 64x36 < "$raw" 2>/dev/null | head -c 1 >/dev/null
status=${PIPESTATUS[0]}
if [ "$status" -eq 1 ]; then
	pass "a closed stdout ends the run with exit 1, not SIGPIPE"
else
	fail "a closed stdout gave exit $status, not 1"
fi
rm -f "$raw" "$cues"

#---------------------------------------------------------------------------
# The constructor: each run is a process of its own, because the log is
# opened once per process. rbtest makes a fresh folder with a quote in its
# name unless REBATE_LOG_DIR names one; the second run names a plain one.
#---------------------------------------------------------------------------
step "construct"
plain="$( mktemp -d )"
for label in "a quote in the log folder's name" "a plain log folder"; do
	if [ "$label" = "a plain log folder" ]; then
		out=$( REBATE_LOG_DIR="$plain/logs" "$RBTEST" --construct --size 320x180 2>&1 )
	else
		out=$( env -u REBATE_LOG_DIR "$RBTEST" --construct --size 320x180 2>&1 )
	fi
	if [ $? -eq 0 ]; then
		pass "$label: $( printf '%s\n' "$out" | grep '^construct: [0-9]' )"
	else
		fail "rbtest --construct, $label"
		printf '%s\n' "$out" | sed 's/^/      /'
	fi
done
rm -rf "$plain"

#---------------------------------------------------------------------------
# Each instant drawn three times, as Resolume draws its preview, its output and
# its thumbnails, must be the picture drawn once: nothing may step per call.
# Auto Levels (the one thing smoothed over time), grain (the film frame), a
# leak and the 35 mm strip, over 40 frames of the moving card. The control:
# frame 39 against frame 40 must differ, or the comparison could see nothing.
#---------------------------------------------------------------------------
step "repeat"
dir="$( mktemp -d )"
args=( --size 320x180 --set "Auto Levels=1" --set "Grain Amount=1" --set "Format=2" --set "Leak Amount=0.5" )
if "$RBTEST" "${args[@]}" --frames 40 --repeat 1 --out "$dir/once.png" >/dev/null 2>&1 \
   && "$RBTEST" "${args[@]}" --frames 40 --repeat 3 --out "$dir/thrice.png" >/dev/null 2>&1 \
   && "$RBTEST" "${args[@]}" --frames 39 --repeat 1 --out "$dir/before.png" >/dev/null 2>&1; then
	if cmp -s "$dir/once.png" "$dir/before.png"; then
		fail "frames 39 and 40 render the same -- the repeat comparison cannot see a difference"
	elif cmp -s "$dir/once.png" "$dir/thrice.png"; then
		pass "40 frames drawn three times each are byte-identical to drawn once (and frame 39 differs from 40)"
	else
		fail "drawing each frame three times changes the picture -- something steps per call, not per host time"
	fi
else
	fail "rbtest --repeat did not render"
fi
rm -rf "$dir"

step "sweep"
if out=$(python3 tools/sweep.py --binary "$RBTEST" 2>/dev/null); then
	pass "$( printf '%s\n' "$out" | tail -1 )"
else
	fail "tools/sweep.py reports a dead control"
	printf '%s\n' "$out" | grep -E '^DEAD|DEAD CONTROLS' | sed 's/^/      /'
fi

step "bench (for the record)"
"$RBTEST" --bench --frames 60 2>&1 | sed -n '3,7p' | sed 's/^/   /'
printf '   OpenFX (CPU):\n'
"$RBTEST" --bench-cpu --size 1920x1080 --frames 10 2>&1 | sed -n '2,3p' | sed 's/^/   /'

BUNDLE="$BUILD/Rebate.bundle"
BIN="$BUNDLE/Contents/MacOS/Rebate"

if [ "$(uname)" = "Darwin" ] && [ -d "$BUNDLE" ]; then
	step "registration"
	# `nm ... | grep -q X` FAILS when grep FINDS its match under `set -o pipefail`:
	# grep exits at once, nm takes SIGPIPE, and the pipeline reports failure.
	# Capture and match instead of piping.
	syms=$(nm -gU "$BIN" 2>/dev/null)
	case "$syms" in
		*_plugMain*) pass "exports plugMain" ;;
		*) fail "no plugMain -- the bundle contains no plugin" ;;
	esac

	step "lipo"
	archs=$(lipo -archs "$BIN" 2>/dev/null)
	case "$archs" in *arm64*) pass "arm64 present" ;; *) fail "no arm64 (got: $archs)" ;; esac
	case "$archs" in *x86_64*) pass "x86_64 present" ;; *) fail "no x86_64 (got: $archs) -- a universal build was asked for" ;; esac

	step "plist"
	exe=$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$BUNDLE/Contents/Info.plist" 2>/dev/null)
	ident=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$BUNDLE/Contents/Info.plist" 2>/dev/null)
	if [ -n "$exe" ] && [ -f "$BUNDLE/Contents/MacOS/$exe" ]; then
		pass "CFBundleExecutable ($exe) is on disk"
	else
		fail "CFBundleExecutable is '$exe' but no such binary exists -- codesign will fail after the tag"
	fi
	if [ "$ident" = "com.stoatworks.ffgl.rebate" ]; then
		pass "CFBundleIdentifier is $ident"
	else
		fail "CFBundleIdentifier is '$ident'"
	fi

	step "codesign"
	tmp=$(mktemp -d)
	cp -R "$BUNDLE" "$tmp/" 2>/dev/null
	if codesign --force --sign - --timestamp=none "$tmp/Rebate.bundle" >/dev/null 2>&1; then
		pass "ad-hoc signs (the command the release job runs)"
	else
		fail "ad-hoc signing failed"
	fi
	rm -rf "$tmp"

	step "oxbow"
	OXBOW="${OXBOW:-$OXBOW_REPO/build/oxbow}"
	if [ -x "$OXBOW" ]; then
		probe=$("$OXBOW" probe "$BUNDLE" 2>&1)
		for want in "name:        SW Rebate" "id:          RB01" "type:        effect"; do
			case "$probe" in
				*"$want"*) pass "host sees '$want'" ;;
				*) fail "host does not see '$want' -- see: $OXBOW probe $BUNDLE" ;;
			esac
		done
		self=$("$OXBOW" selftest "$BUNDLE" 2>&1)
		case "$self" in
			*"selftest:    PASS"*) pass "instantiates through plugMain and renders 120 frames" ;;
			*) fail "oxbow selftest did not pass -- see: $OXBOW selftest $BUNDLE" ;;
		esac
	else
		printf '   skipped: oxbow not built at %s\n' "$OXBOW"
	fi
fi

#---------------------------------------------------------------------------
# The OpenFX bundle.
#
# cmake/InfoOFX.plist.in is copied from repo to repo, and a copy with the
# previous plugin's name in CFBundleExecutable does not fail the build: the
# bundle assembles, lipo and nm pass, ofxprobe loads it and renders a correct
# frame. It fails at RELEASE time, in codesign, with a message that never
# mentions the plist. So: the plist against the binary on disk, and the exact
# codesign the release job runs, against a copy.
#
# ofxprobe scans /Library/OFX/Plugins as well as --dir, and the first bundle
# declaring an identifier wins -- an installed Rebate there would be what got
# probed. Checked rather than assumed.
#---------------------------------------------------------------------------
OFX_BUNDLE="$BUILD/Rebate.ofx.bundle"
OFX_BIN="$OFX_BUNDLE/Contents/MacOS/Rebate.ofx"
if [ "$(uname)" = "Darwin" ]; then
	step "openfx"
	if [ ! -d "$OFX_BUNDLE" ]; then
		fail "no OpenFX bundle at $OFX_BUNDLE (built with -DBUILD_OFX=OFF?)"
	else
		exe=$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$OFX_BUNDLE/Contents/Info.plist" 2>/dev/null)
		ident=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$OFX_BUNDLE/Contents/Info.plist" 2>/dev/null)
		if [ -n "$exe" ] && [ -f "$OFX_BUNDLE/Contents/MacOS/$exe" ]; then
			pass "CFBundleExecutable ($exe) is on disk"
		else
			fail "CFBundleExecutable is '$exe' but no such binary exists -- codesign will fail after the tag"
		fi
		if [ "$ident" = "com.stoatworks.rebate.ofx" ]; then
			pass "CFBundleIdentifier is $ident"
		else
			fail "CFBundleIdentifier is '$ident'"
		fi

		syms=$(nm -gU "$OFX_BIN" 2>/dev/null)
		case "$syms" in
			*_OfxGetPlugin*) pass "exports OfxGetPlugin" ;;
			*) fail "no OfxGetPlugin -- no host will see a plugin" ;;
		esac

		archs=$(lipo -archs "$OFX_BIN" 2>/dev/null)
		case "$archs" in *arm64*) pass "arm64 present" ;; *) fail "no arm64 (got: $archs)" ;; esac
		case "$archs" in *x86_64*) pass "x86_64 present" ;; *) fail "no x86_64 (got: $archs)" ;; esac

		tmp=$(mktemp -d)
		cp -R "$OFX_BUNDLE" "$tmp/" 2>/dev/null
		if codesign --force --sign - --timestamp=none "$tmp/Rebate.ofx.bundle" >/dev/null 2>&1; then
			pass "ad-hoc signs (the command the release job runs)"
		else
			fail "ad-hoc signing the OpenFX bundle failed"
		fi
		rm -rf "$tmp"

		OFXPROBE="${OFXPROBE:-$BRIDGE/build/ofxprobe}"
		if [ ! -x "$OFXPROBE" ]; then
			printf '   skipped: ofxprobe not built at %s\n' "$OFXPROBE"
		else
			installed=$(grep -rl "com.stoatworks.rebate" /Library/OFX/Plugins 2>/dev/null)
			if [ -n "$installed" ]; then
				fail "an installed bundle in /Library/OFX/Plugins declares com.stoatworks.rebate; ofxprobe may load it instead: $installed"
			fi
			manifest=$("$OFXPROBE" --dir "$BUILD" --manifest com.stoatworks.rebate 2>&1)
			case "$manifest" in
				*"\"label\": \"Rebate\""*"\"grouping\": \"Stoatworks\""*) pass "ofxprobe loads com.stoatworks.rebate as Rebate, in Stoatworks" ;;
				*) fail "ofxprobe does not describe com.stoatworks.rebate as Rebate / Stoatworks -- see: $OFXPROBE --dir $BUILD --manifest com.stoatworks.rebate" ;;
			esac
			case "$manifest" in
				*"\"bundlePath\": \"$PWD/$OFX_BUNDLE\""*|*"\"bundlePath\": \"$OFX_BUNDLE\""*) pass "the bundle ofxprobe loaded is this build's" ;;
				*) fail "ofxprobe loaded com.stoatworks.rebate from somewhere other than $OFX_BUNDLE" ;;
			esac
			out="$(mktemp -d)/ofx.bmp"
			result=$("$OFXPROBE" --dir "$BUILD" --render com.stoatworks.rebate --size 640x360 --out "$out" 2>&1)
			if ! grep -q "rendered" <<<"$result"; then
				fail "the OpenFX bundle does not render"
				sed 's/^/       /' <<<"$result"
			elif grep -qE "^ *0 of [0-9]+ bytes differ" <<<"$result"; then
				fail "the OpenFX bundle renders its input unchanged"
			else
				pass "renders ($(grep -oE '[0-9]+ of [0-9]+ bytes differ' <<<"$result") from the input)"
			fi
			rm -rf "$(dirname "$out")"

			# Encoding is OpenFX only and has no GLSL: rbtest --linear holds
			# the CPU branch to the sRGB path, and this holds the plugin to the
			# branch. On a black-and-white card both encodings hand the film
			# the same light (the decode keeps 0 and 1), so Linear differs only
			# by the scan's missing encode, which never raises a value: the
			# frames must differ, and Linear's mean must be the lower.
			bw="$(mktemp -d)"
			python3 - "$bw/bw.ppm" <<'PY'
import sys
w, h = 320, 180
px = bytearray()
for y in range(h):
    for x in range(w):
        px += bytes((255, 255, 255) if (x // 16 + y // 16) % 2 else (0, 0, 0))
open(sys.argv[1], 'wb').write(b'P6\n%d %d\n255\n' % (w, h) + px)
PY
			encoded=$("$OFXPROBE" --no-system-dirs --dir "$BUILD" --render com.stoatworks.rebate --in "$bw/bw.ppm" --set encoding=0 2>&1)
			linear=$("$OFXPROBE" --no-system-dirs --dir "$BUILD" --render com.stoatworks.rebate --in "$bw/bw.ppm" --set encoding=1 2>&1)
			meanOf() { awk '/out mean/ { print ($4 + $5 + $6) / 3; exit }' <<<"$1"; }
			hashOf() { grep -oE 'fnv1a64 [0-9a-f]+' <<<"$1"; }
			if grep -q WARNING <<<"$encoded$linear" || [ -z "$(hashOf "$linear")" ]; then
				fail "Encoding is not a parameter ofxprobe can set, or Linear does not render"
				grep -E 'WARNING|rendered|status' <<<"$linear" | sed 's/^/       /'
			elif [ "$(hashOf "$encoded")" = "$(hashOf "$linear")" ]; then
				fail "Encoding: Linear renders the same frame as sRGB -- the control is not wired"
			elif ! awk -v l="$(meanOf "$linear")" -v e="$(meanOf "$encoded")" 'BEGIN { exit !( l < e ) }'; then
				fail "Encoding: Linear is not darker than sRGB on a black-and-white card ($(meanOf "$linear") vs $(meanOf "$encoded"))"
			else
				pass "Encoding: Linear is wired: mean $(meanOf "$linear") against sRGB's $(meanOf "$encoded") on a black-and-white card"
			fi
			rm -rf "$bw"
		fi

		#-------------------------------------------------------------------
		# Resolve's Fusion page reports kOfxImageEffectPropFrameRate on the
		# effect but on no clip; a clip's getFrameRate() throws in the Support
		# library, and a throw out of render fails the comp. The fleet's
		# extended test host has --quirks fusion, stricter than Fusion: it
		# withholds the effect's rate too. It is not in a repo yet: point
		# OFXHOST at it, or this skips. Under the quirk the grain clock must
		# fall back to 24 fps: the frame must equal a 24 fps host's, and must
		# not move when the host's (unreported) rate does.
		#-------------------------------------------------------------------
		step "openfx under --quirks fusion"
		QUIRKHOST="${OFXHOST:-$OFXPROBE}"
		help=$("$QUIRKHOST" --help 2>&1)
		case "$help" in
			*"--quirks"*)
				card="$(mktemp -d)"
				python3 - "$card/in.ppm" <<'PY'
import sys
w, h = 320, 180
px = bytearray()
for y in range(h):
    for x in range(w):
        px += bytes(((x * 255) // w, (y * 255) // h, 255 if (x // 20 + y // 20) % 2 else 40))
open(sys.argv[1], 'wb').write(b'P6\n%d %d\n255\n' % (w, h) + px)
PY
				hashOf() { grep -oE 'fnv1a64 [0-9a-f]+' <<<"$1"; }
				common=( --no-system-dirs --dir "$BUILD" --render com.stoatworks.rebate --in "$card/in.ppm" --set grainAmount=1 --time 50 )
				quirk=$("$QUIRKHOST" "${common[@]}" --quirks fusion 2>&1)
				quirk30=$("$QUIRKHOST" "${common[@]}" --quirks fusion --frame-rate 30 2>&1)
				at24=$("$QUIRKHOST" "${common[@]}" --frame-rate 24 2>&1)
				at30=$("$QUIRKHOST" "${common[@]}" --frame-rate 30 2>&1)
				if [ -z "$(hashOf "$quirk")" ]; then
					fail "does not render under --quirks fusion"
					sed 's/^/       /' <<<"$quirk" | tail -5
				elif [ "$(hashOf "$quirk")" != "$(hashOf "$at24")" ]; then
					fail "under --quirks fusion the frame differs from a 24 fps host's"
				elif [ "$(hashOf "$quirk")" != "$(hashOf "$quirk30")" ]; then
					fail "under --quirks fusion the frame moved with a frame rate the host does not report"
				elif [ "$(hashOf "$at24")" = "$(hashOf "$at30")" ]; then
					fail "24 and 30 fps hosts give the same frame -- the check cannot see the clock"
				else
					pass "renders with no frame rate, as a 24 fps host would ($(hashOf "$quirk"))"
				fi
				rm -rf "$card"
				;;
			*)
				printf '   skipped: no test host with --quirks at %s (set OFXHOST)\n' "$QUIRKHOST"
				;;
		esac
	fi
fi

# ---------------------------------------------------------------------------
# Arena presets: the XML compiled into the plugin (presets/arena/**.xml) must be
# what presets/arena.json says, built by the fleet kit in
# stoatworks-backend/resolume-presets. The kit lives outside this repo, so a
# machine without the backend checkout skips the check.
# ---------------------------------------------------------------------------
step "Arena presets"
KIT="${ARENA_PRESETS_KIT:-$HOME/Projects/infrastructure/stoatworks-backend/resolume-presets/arena_presets.py}"
if [[ ! -f "$KIT" ]]; then
	printf '   skipped: no kit at %s -- presets/arena/**.xml is UNCHECKED\n' "$KIT"
elif python3 "$KIT" build . --check >/dev/null 2>&1; then
	pass "presets/arena/**.xml agrees with presets/arena.json"
else
	fail "presets/arena/**.xml is stale: run $KIT build ."
fi

printf '\n'
if [ "$failures" -eq 0 ]; then
	printf '\033[32mall checks passed\033[0m\n'
else
	printf '\033[31m%d check(s) failed\033[0m\n' "$failures"
fi
exit $(( failures > 0 ? 1 : 0 ))
