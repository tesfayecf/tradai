/// What the licences screen shows beyond the Dart packages Flutter collects
/// itself: the model packs with their source, the addresses of the licences
/// they name, the native libraries with the notices of the code inside them,
/// and where the source code is (decisions 0027 and 0028).
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../catalog/catalog.dart';
import 'sherpa_onnx_notices.dart';
import 'tinyasr_notices.dart';

export 'sherpa_onnx_notices.dart' show sherpaOnnxPackageName;
export 'tinyasr_notices.dart' show tinyAsrPackageName;

/// Where the source code of every released version is: each release's tag
/// holds the source of its build (GPL-3.0, section 6).
const sourceCodeUrl = 'https://github.com/tesfayecf/tradai/releases';

/// The text at the top of the licences screen.
const appLegalese =
    'Tradai is free software, licensed under the GNU General Public License, '
    'version 3 or later (GPL-3.0-or-later). The source code of every version '
    'is at $sourceCodeUrl.';

/// The package name the notices of ONNX Runtime are grouped under.
const onnxRuntimePackageName = 'ONNX Runtime';

/// The text file of ONNX Runtime's `ThirdPartyNotices.txt` at version 1.28.2,
/// the version of the `libonnxruntime.so` that `sherpa_onnx` ships. It is
/// bundled unchanged and read only when the licences page opens.
const onnxRuntimeThirdPartyNoticesAsset =
    'assets/licences/onnxruntime-third-party-notices.txt';

/// The line that separates the components in that file.
const _noticeSeparator = '\n_____\n';

/// The notice of ONNX Runtime, which ships as a native library inside the
/// sherpa-onnx package; that package's own licence file does not carry it.
const onnxRuntimeNotice = '''MIT License

Copyright (c) Microsoft Corporation

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.''';

/// The package name the model entries are grouped under.
const modelsPackageName = 'Language models';

/// The entries for the licences screen that need no file: one per model pack
/// (title, licence, source), one with the address of each licence the packs
/// name, the notice of ONNX Runtime itself, and the notices of the code
/// sherpa-onnx links statically and of TinyASR.
List<LicenseEntry> appLicenceEntries() => [
  for (final pack in Catalog.packs.values)
    LicenseEntryWithLineBreaks([
      modelsPackageName,
    ], '${pack.title}\n\n${pack.licence}\n\nSource: ${pack.source}'),
  LicenseEntryWithLineBreaks(
    [modelsPackageName],
    [
      'Licence texts',
      for (final MapEntry(:key, :value) in licenceLinks.entries) '$key: $value',
    ].join('\n\n'),
  ),
  const LicenseEntryWithLineBreaks([onnxRuntimePackageName], onnxRuntimeNotice),
  for (final notice in sherpaOnnxNotices)
    LicenseEntryWithLineBreaks([sherpaOnnxPackageName], notice),
  for (final notice in tinyAsrNotices)
    LicenseEntryWithLineBreaks([tinyAsrPackageName], notice),
];

/// One entry for each component in the third-party notices of ONNX Runtime
/// (the file is read from [bundle]).
Stream<LicenseEntry> onnxRuntimeThirdPartyEntries(AssetBundle bundle) async* {
  final text = await bundle.loadString(onnxRuntimeThirdPartyNoticesAsset);
  for (final part in text.split(_noticeSeparator)) {
    if (part.trim().isEmpty) continue;
    yield LicenseEntryWithLineBreaks([onnxRuntimePackageName], part.trim());
  }
}

/// Everything [appLicenceEntries] and [onnxRuntimeThirdPartyEntries] give,
/// for the licences page: the large file is read when the page asks for it.
Stream<LicenseEntry> allLicenceEntries([AssetBundle? bundle]) async* {
  yield* Stream.fromIterable(appLicenceEntries());
  yield* onnxRuntimeThirdPartyEntries(bundle ?? rootBundle);
}
