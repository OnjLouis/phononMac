# Native runtime

Apply `ptts-upstream-ar-fr-0.10.2.patch` after `ptts-desktop-notation.patch`.
It ports Gradium's [Arabic names](https://github.com/gradium-ai/xn-ptts/pull/500)
and [French readings](https://github.com/gradium-ai/xn-ptts/pull/508)
[updates](https://github.com/gradium-ai/xn-ptts/pull/512) from xn-ptts
0.10.2 (MIT OR Apache-2.0). Keep the existing runtime and model files.
The Arabic rule names an isolated letter but leaves marked input intact
for the screen reader's spelling prompts. Run the Arabic and French
preprocessing tests as well as the existing English and language checks.

## 2.0.12 build 42

After the build 41 patches, apply `prepare.patch` with `git apply --unidiff-zero`
and copy `prepare.rs` to `ptts-ffi/src/prepare.rs`. Rebuild the macOS slice
with the matching header. The exporter is adapted from Gradium 0.8.5.
Do not include locally compiled models in the app.

## 2.0.11 build 41

After the 0.8.5 patches below, apply `ptts-upstream-english-487-489.patch`
and then `ptts-desktop-notation.patch`. The first includes Gradium's
English reading and dash rules with compatibility fixes (MIT OR Apache-2.0).
The second covers scores, compact durations, fractions in context and energy
units. Run `context_for_desktop_reading` and the sterling test on the exact
runtime before building the arm64 macOS slice.

## 2.0.6 build 33

Use the same pinned 0.8.5 source. After the Core ML and Hindi patches
below, apply `ptts-english-reading.patch`, `ptts-british-english.patch`, and
`ptts-english-cardinals.patch` in that order. Build the locked release
with Rust path remapping for the checkout, Cargo cache and home directory
so local build paths are not embedded in the binary. Model assets are unchanged.

For builds after 33, apply `ptts-english-sterling-v085.patch` after those
patches. It restores English pounds, penny and pence and spells out the
exact sterling hundredths. Keep the matching preprocessing regression tests.
Then apply `ptts-upstream-english-482.patch` followed by
`ptts-upstream-english-482-order.patch` for the English text rules from
[Gradium PR 482](https://github.com/gradium-ai/xn-ptts/pull/482)
(MIT OR Apache-2.0). Both apply to the same 0.8.5 runtime.
Before packaging, verify `english_sterling_preserves_the_exact_amount`
actually runs and passes. A successful filtered run with zero tests means
the sterling regression fixture is missing from the source being built.

## 2.0.3 build 30

Use xn-ptts revision `8ca8cb0bb553eea63c2fa5c14646beffa6b67086` (v0.8.5)
for this build. Apply `macos-coreml-and-checkpoint.patch` followed by
`hindi-normalize.patch` and build the locked `ptts-ffi` release for
`aarch64-apple-darwin`. The same stock Core ML assets and downloadable
checkpoints are used. Individual spelling prompts live in `SpeechCore`.

## Earlier 0.6.0 build

The Swift wrapper retains its existing streaming and cancellation interface.
The native Apple Silicon library is built from Gradium Phonon 0.6.0, revision
`95bf24d1ca5e94f0f62abe588b1ccb6f093bcc9c`, with the merged sentence-grouping
change from [upstream pull request 326](https://github.com/gradium-ai/xn-ptts/pull/326).
Gradium's Core ML attention-window, activation and decoder-configuration
corrections are included. No model checkpoint or voice tensors were retrained.

- [Upstream source](https://github.com/gradium-ai/xn-ptts/tree/95bf24d1ca5e94f0f62abe588b1ccb6f093bcc9c)
- Source tarball SHA256: `0c49b01bc003ee4d71d13d1b01de7d16ffd1bf2609646e55c7f2d58c5da9f266`
- PR 326 diff SHA256: `94709891e40ba8cd47a48dd73eea69910a844abcefb9d0ba1dc1254ccabadfa1`
- Apply `ptts-english-sterling.patch` after PR 326 to correct UK currency in
  English speech and include the preprocessing regression tests.
- XCframework archive SHA256: `f796c41924fedc4d034912410e169ed0f0b1b5b7061c808a0e5bcdfef5950e57`

The library contains arm64 macOS and iOS device slices, built with Rust 1.98.1
from the locked dependency graph. Build `ptts-ffi` for
`aarch64-apple-darwin` and `aarch64-apple-ios`, then use `xcodebuild
-create-xcframework` with `ptts-ffi/include/ptts.h` and a `PhononCore` module map.
The supported deployment targets remain macOS 15 and iOS 18.

The multilingual Core ML export uses 200-token prefill, 50-token sentence
grouping, context 1200, maximum 859 frames and Mimi window 250. The tokenizer
and voice tensors are unchanged. Keep `bundle.json` with the model resources;
its file hashes and original accented display names must be preserved. Stored
voice filenames remain ASCII to survive installation across filesystems.

Local wrapper changes verify and stage bundled models before replacement,
restore the previous directory if the replacement move fails, and preserve a
matching export's compiled cache. They do not change the public speech API.
Upstream and dependency licence notices are in `Resources/Licenses`.

After the 2.0.14 runtime patches, apply these in order for 2.0.15: ptts-sentences-505.patch, ptts-standards-519-521.patch, ptts-multilingual-notation.patch.

Apply ptts-polish-scores.patch and then ptts-appointment-dates.patch after the multilingual notation patch.
