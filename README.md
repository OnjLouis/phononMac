# Phonon for Mac

## App support and voice requests

Think of this app as the shopkeeper and Gradium as the maker. We make
Gradium's voices available on this platform and help when they don't work
here. Gradium makes the speech models and decides what to add to them.

- Report problems with installation, downloads, accessibility, voice imports,
  or playback in [this app's GitHub issues](https://github.com/OnjLouis/phononMac/issues).
- Request new voices, languages, or expressive and emotional speaking styles
  through [Gradium's Phonon feedback form](https://gradium.ai/feedback?product=on-device-tts&type=improvement).

## What's new in 2.0.7

English voices read prices marked with the pound sign in pounds and pence,
including the exact fractional amount. No new voice download is required.

## What's new in 2.0.6

Clearer English numbers and selected pronunciations, including British "and"
in larger quantities. Arabic spelling names taa marbuta and alif maqsura.

## What's new in 2.0.5

- Optional **Volume boost** makes Phonon louder in the app preview,
  VoiceOver, and other macOS speech clients. It is off by default.

## What's new in 2.0.4

Arabic typing echo and spelling now name hamza above alif.
Ordinary Arabic words are unchanged.

## What's new in 2.0.3

Five new built-in English voices: Reuben and Tilly (UK), and Sterling,
Marlowe and Brooklyn (US). No model download is needed.

Improved letter and digit pronunciation in explicit spelling requests.
English speech reads standalone Ctrl as Control.

## What's new in 2.0.2

Import and preview voices with an installed language pack. When a pack is
removed the voice remains in Manage Imported Voices and can be reassigned or
used again after the pack is reinstalled.

## What's new in 2.0.0

- Manage Languages adds ten optional languages and 58 voices that work offline
  after download. Installed packs appear first; Status names them.
- Previous and Next announce the destination language or voice and wrap.
- Stop stays in the tab order after a preview ends. Quitting during a
  download offers to keep Phonon open or cancel and quit.

Offline, multilingual Phonon voices for VoiceOver and other macOS speech
applications. Includes 107 voices in English, French, German, Spanish and
Portuguese, with English character voices available in VoiceOver as well.

Requires macOS 15 or later on Apple Silicon. Speech runs locally;
no server, account or first-use model download is needed.

## Downloads

- [Latest Mac release](https://github.com/OnjLouis/phononMac/releases/latest)
- [Phonon for iPhone and iPad on the App Store](https://apps.apple.com/app/phonon/id6828988617)
- [Report an issue](https://github.com/OnjLouis/phononMac/issues)
- [Phonon for NVDA](https://github.com/OnjLouis/phononNVDA)
- [Phonon SAPI for Windows](https://github.com/OnjLouis/phononSAPI)
- [Software catalogue](https://onj.me/software), [contact](https://onj.me/contact)
  and [donate](https://onj.me/donate)

The free iOS and iPadOS edition provides the same 107 built-in voices for
VoiceOver, with offline on-device speech. It requires iOS or iPadOS 18 or later.
Open it once to prepare the voices, then choose them in VoiceOver's speech
settings; the companion app does not need to stay open.

Copy the app from the DMG into Applications, open it and wait for Ready.
Choose a voice and use Test Voice. Add a Phonon voice in VoiceOver Utility and
select it. Keep a familiar Apple voice available as an alternative. Closing the
settings app does not disable the voices. The first utterance may take several
seconds while Core ML prepares the model; subsequent speech streams immediately.

**Manage Languages** offers 58 more voices in ten languages. Open Phonon
to prepare existing downloads without downloading them again. Preparation
requires extra storage. Phonon keeps the original models for CPU fallback
and imported voices. The main status reports the last successful engine for
the selected preview model, and Manage Languages reports it per language.

VoiceOver controls rate, pitch and volume. Navigating cancels obsolete speech.
Turn on **Ignore system pitch changes** in the Phonon app to keep a voice at
its natural pitch. Rate and volume still follow VoiceOver.
Turn on **Volume boost** in the Phonon app to add up to about 3.5 dB,
with a soft limiter to prevent clipping. It takes effect on the next
utterance and respects mute.
The app's Help button opens the complete manual.

In 1.0.7, Phonon responds correctly to rate changes in macOS speech clients
such as `say`. If VoiceOver sounds faster after updating, lower its rate to
your preferred speed.

## Updates

Version 1.0.6 adds **Manage Imported Voices** for compatible `.safetensors`
files and preview examples in the selected language. The 107 built-in voices,
their identifiers, and saved settings are unchanged. Earlier release notes are
in the included manual.

Choose Never, Hourly or Daily checking in the settings app, or check immediately.
Checks run only while that app is open. Updates verify the Phonon signature,
size, hash, Apple developer identity and notarization before replacement, and
preserve preferences and prepared models. VoiceOver can continue using its
loaded voice; restart VoiceOver afterward when convenient.

Speech text and audio stay on the Mac. Only update checks and approved downloads
contact GitHub. No login item or background update service is installed.

## Credits and Licences

By Andre Louis, with development assistance from OpenAI Codex. The native
runtime is [Gradium's Phonon](https://github.com/gradium-ai/xn-ptts), based on
Kyutai's Pocket TTS and Mimi. Voices come from
[Gradium's catalogue](https://huggingface.co/gradium/phonon-voices).
Rate and pitch processing use [Sonic by Bill Cox](https://github.com/waywardgeek/sonic).

Application code is GPL-3.0-or-later. Third-party runtime code is MIT OR
Apache-2.0; the catalogue and Sonic are Apache-2.0. The bundled
[40M multilingual model](https://huggingface.co/gradium/phonon-40m-multilingual)
is CC BY-NC 4.0, restricting commercial use. It was converted to Core ML, not
retrained. Original notices are included. This is an independent project, not
an official or endorsed Gradium or Apple product.

## Building

The project uses Swift Package Manager and XcodeGen. Run `swift test` for unit
tests, then `xcodegen generate` and build the generated PhononMac scheme in
Xcode. The app and speech extension must be signed with the same developer team
and shared app-group entitlement for installation.

The native library is built from [xn-ptts 0.8.5](https://github.com/gradium-ai/xn-ptts/tree/8ca8cb0bb553eea63c2fa5c14646beffa6b67086).
Follow [the native runtime notes](Vendor/PhononTTS/Runtime.md) for the
ordered patches and local Core ML exporter before building the library.
Then build `ptts-ffi` with
`cargo build --locked --release --target aarch64-apple-darwin -p ptts-ffi`
and `MACOSX_DEPLOYMENT_TARGET=15.0`. Wrap the resulting static library and
upstream `ptts.h` in an XCFramework named `PhononCore.xcframework`, using
`PhononCore` as the header module name, and place it in `Vendor/PhononTTS`.

Model assets are not duplicated in the source repository. Obtain the matching
multilingual Core ML export using Gradium's export tools, or copy the Models
resource directory from a release app into `Resources/Models` under its original
licence. Also copy `Projection.bin` from the same release app's resources into
`Resources`; it contains the matching model's speaker projection for imported
voices. Preserve the model inventory and ASCII voice resource names.
Do not substitute another model checkpoint without rebuilding and testing its
configuration. The provider generates audio locally and does not contact GitHub.


## Changelog

### 2.0.16

Full slash dates now use local month names or the usual spoken date form in all 15 languages. For ambiguous dates, US English reads month first and UK English reads day first. Polish scores and ratios use clearer number endings.

Short calendar dates such as Mon 28 Dec are expanded in context. Portuguese voices read plain hundreds and thousands more reliably.

### 2.0.15

German voices read take numbers and recording filenames more reliably. Common fractions before units, ratios and scores have clearer readings in more languages. Korean and Japanese voices no longer treat the hyphen in supported recording labels as a minus sign. Swedish technical names and sentence breaks around abbreviations and decimals have also improved.

### 2.0.14

- French voices now spell out list positions such as 11 sur 33 to help prevent skipped or repeated numbers.

### 2.0.13

- Choose App language independently of the voice. Menus and Help are available
  in 15 languages. The default follows macOS.
- The settings window adapts to longer labels and narrower widths.
- All ten optional languages now read emoji names. Arabic spelling includes
  vowel marks and raa. Arabic and French pronunciation has improved.

### 2.0.12

- Downloaded voices can now use the same Core ML pipeline as built-in voices.
- Status reports Core ML or CPU after speech. The original CPU engine remains
  available for imported voices in downloaded languages and recovery.
- Existing language packs are prepared locally. No repeat download is needed.

### 2.0.11

- English voices distinguish scores from times, read fractions in context and
  expand compact durations such as `1m 39s`.
- Clearer dates, battery and energy units, chapter numbers and long identifiers.
  A bare slash pair can still be a date. Hyphens in addresses and options are preserved.

### 2.0.10

- English voices read standalone digits more clearly.
- Preserve VoiceOver's requested pauses even when reading fallback is off,
  including between a letter and its phonetic hint.

### 2.0.9

- Fixes voice preparation after updating by restoring Reuben, Tilly,
  Sterling, Marlowe and Brooklyn. All 107 built-in voices are included.
- Existing imports, settings and language packs are kept.

### 2.0.8

- Adds a separate reading fallback language and voice; VoiceOver controls its
  own rotor and voice selection. The Phonon setting only affects matching
  text sent to Phonon's provider.
- Restores pounds and pence, and keeps Gradium's English text fixes, Phonon's
  British numbers, and the Arabic spelling corrections.
- The main window fits smaller displays and keeps Status and actions in view.
  Saved voice files can open directly in Phonon for import.
