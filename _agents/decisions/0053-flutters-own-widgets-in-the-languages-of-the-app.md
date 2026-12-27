# 0053: Flutter's own widgets speak the languages of the app

- **Status:** Accepted; completes [0030](0030-the-interface-in-the-languages-of-the-app.md)
- **Date:** 2026-12-27

## Context

Decision 0030 left the texts of Flutter's own widgets in English: the back button's tooltip, the bar that
copies and pastes, the names screen readers give to dialogs, menus and lists that open, and the title of the
licences page. A person who has the screen read to them met English on every screen. The brief for the app
work of 27 December 2026 asks for localized labels for screen readers.

## Decision

- `WidgetTexts` (`lib/ui/strings/widget_texts.dart`) extends Flutter's `DefaultMaterialLocalizations` and
  replaces the texts this app can show, in the nine languages other than English. Its fields are required,
  so a language that lacks one does not compile; a test checks that every language of the catalog is there.
- `StringsScope` provides it to everything below it, in the interface language, with
  `Localizations.override`. The `locale` of `MaterialApp` stays unset, as decision 0030 chose.

## Rationale

It closes the gap without the `flutter_localizations` package
([decision 0003](0003-minimal-dependencies-own-platform-code.md)). Dates, times and keyboard keys are left out
because nothing in the app shows them.

## Alternatives considered

- **`flutter_localizations`:** a dependency, rejected in decision 0030 for the same reason.

## Consequences

- Adding a language needs its texts here too; the test fails until then.
- Using a widget with other texts of Flutter's (a date picker, for example) needs them added.
- The word "Powered by Flutter" and the licence texts stay English. The translations were written by Claude and
  not reviewed by native speakers, like those of decision 0030.
