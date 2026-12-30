/// What a download of packs tells the person: how far it is, what it waits
/// for and why it stopped.
library;

import '../catalog/pack_store.dart';
import 'pack_names.dart';
import 'strings/app_strings.dart';

/// How far [download] is, in one line.
String progressText(AppStrings strings, PackDownload download) {
  if (download.waitingFor case final failure?) {
    return waitingText(strings, failure);
  }
  final time = timeLeftText(strings, download.timeLeft);
  return [bytesText(strings, download), ?time].join(' · ');
}

/// The bytes that arrived, or that files are being prepared.
String bytesText(AppStrings strings, PackDownload download) =>
    switch (download.stage) {
      InstallStage.unpacking || InstallStage.checking => strings.preparingFiles,
      InstallStage.downloading || InstallStage.waiting => strings.downloadedOf(
        megabytes(download.received),
        megabytes(download.total),
      ),
    };

/// The time [left] in words, or null when it is not known.
String? timeLeftText(AppStrings strings, Duration? left) => switch (left) {
  null => null,
  < const Duration(minutes: 1) => strings.underMinuteLeft,
  _ => strings.minutesLeft((left.inSeconds / 60).ceil()),
};

/// What a download that stopped for [failure] tells the person.
String failureText(AppStrings strings, DownloadFailure failure) =>
    switch (failure) {
      DownloadFailure.network || DownloadFailure.server => strings.failedServer,
      DownloadFailure.unavailable => strings.failedUnavailable,
      DownloadFailure.damaged => strings.failedDamaged,
      DownloadFailure.noSpace => strings.failedNoSpace,
      DownloadFailure.storage => strings.failedStorage,
    };

/// What a download that waits to try again tells the person.
String waitingText(AppStrings strings, DownloadFailure failure) =>
    switch (failure) {
      DownloadFailure.network => strings.waitingForNetwork,
      DownloadFailure.damaged => strings.waitingDamaged,
      _ => strings.waitingForServer,
    };
