/// What the licences screen shows beyond the Dart packages Flutter collects
/// itself: the model packs with their source, the addresses of the licences
/// they name, ONNX Runtime and where the source code is (decision 0027).
library;

import 'package:flutter/foundation.dart';

import '../catalog/catalog.dart';

/// Where the source code of every released version is: each release's tag
/// holds the source of its build (GPL-3.0, section 6).
const sourceCodeUrl = 'https://github.com/tesfayecf/tradai/releases';

/// The text at the top of the licences screen.
const appLegalese =
    'Tradai is free software, licensed under the GNU General Public License, '
    'version 3 or later (GPL-3.0-or-later). The source code of every version '
    'is at $sourceCodeUrl.';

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

/// The entries for the licences screen: one per model pack (title, licence,
/// source), one with the address of each licence the packs name, and ONNX
/// Runtime.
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
  const LicenseEntryWithLineBreaks(['ONNX Runtime'], onnxRuntimeNotice),
];
