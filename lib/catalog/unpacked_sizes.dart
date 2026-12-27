/// How much the archives of the catalog take once unpacked, to tell before a
/// download whether the phone has room for it (decision 0048).
library;

import 'catalog.dart';

/// Bytes of an archive's `.tar` ([tar], a temporary file) and of the files
/// kept from it ([files]).
typedef UnpackedSize = ({int tar, int files});

/// The sizes for [source]; twice the download when the archive is not in the
/// table, which a test does not allow for the catalog.
UnpackedSize unpackedSizeOf(ArchiveSource source) =>
    unpackedSizes[source.url.split('/').last] ??
    (tar: 2 * source.bytes, files: 2 * source.bytes);

/// Archive name → sizes, read from the published archives: `tar` is what
/// `bzip2 -dc` writes, `files` the sum of the files less the ones the catalog
/// skips (`ArchiveSource.skipPrefixes`).
const Map<String, UnpackedSize> unpackedSizes = {
  'sherpa-onnx-nemo-fast-conformer-transducer-es-1424-int8.tar.bz2': (
    tar: 136573440,
    files: 136566771,
  ),
  'sherpa-onnx-nemo-transducer-stt_de_fastconformer_hybrid_large_pc-int8.tar.bz2':
      (tar: 136616448, files: 136610134),
  'sherpa-onnx-nemotron-3.5-asr-streaming-0.6b-560ms-int8-2026-06-11.tar.bz2': (
    tar: 684589056,
    files: 682215570,
  ),
  'vits-piper-en_US-ljspeech-medium-int8.tar.bz2': (
    tar: 37662720,
    files: 19356224,
  ),
  'vits-piper-en_US-john-medium-int8.tar.bz2': (tar: 36894720, files: 18589895),
  'vits-piper-ca_ES-upc_ona-x_low-int8.tar.bz2': (
    tar: 26173440,
    files: 7861159,
  ),
  'vits-piper-ca_ES-upc_pau-x_low-int8.tar.bz2': (
    tar: 26173440,
    files: 7863605,
  ),
};
