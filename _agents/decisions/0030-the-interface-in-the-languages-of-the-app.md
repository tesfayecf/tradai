# 0030: The interface in the languages of the app

- **Status:** Accepted; extended to ten languages by [0033](0033-italian-dutch-russian-and-ukrainian.md), and to the names and problems of packs by [0048](0048-downloads-that-check-themselves-and-go-on.md)
- **Date:** 2026-12-12

## Context

Only the hints of a speaker panel were translated (in each panel's own language). Every other text
was English: the conversation screen, settings, packs and link screens, dialogs, tooltips and
labels for screen readers. The app offers six languages (`Catalog.languages`: English, Spanish,
French, German, Catalan, Slovak), so a person who speaks one of them still met an English app
([open questions](../memory/open-questions.md), "Interface language"). Step 5 of the roadmap,
"translate the interface", asks for this. Flutter's own way to localize an app is the
`flutter_localizations` package and `intl` code generation; every package needs a decision
([decision 0003](0003-minimal-dependencies-own-platform-code.md)).

## Decision

- **Our own lookup, no new dependency.** `lib/ui/strings/app_strings.dart` declares one abstract
  class, `AppStrings`, with a getter per message and a method per message that has a variable part.
  `en.dart`, `es.dart`, `fr.dart`, `de.dart`, `ca.dart` and `sk.dart` each implement it, so a
  language that lacks a message does not compile. The panel hints that `UiStrings` held are
  messages of the same class: a speaker panel reads them with `AppStrings.forLanguage(<panel
  language>)`, as before, and every other text with `AppStrings.of(context)`. `UiStrings` is gone.
- **Which language.** The setting `interfaceLanguage` of `AppSettings` is `phone` (the default) or
  one of the six codes. `phone` follows the phone's primary locale
  (`PlatformDispatcher.locale`) when its language is one of the six, and English otherwise
  (`resolveInterfaceLanguage`). A settings file written before the setting existed has no key and
  follows the phone. The settings screen offers "Phone's language" and the six languages, each
  under its own name (the endonym), as the other language choices do.
- **How widgets get it.** `StringsScope`, an inherited widget placed in `MaterialApp.builder` above
  the navigator and the `AppScope`, listens to the settings and to the phone's locale
  (`WidgetsBindingObserver.didChangeLocales`), so a change shows at once, on the screens that are
  already open. Without a scope above them (a test of one screen) the texts are English. The
  start-up screen is under the scope too and follows the phone, as the settings are not loaded yet.
- **What is translated.** Every text the person reads in `lib/ui` and `lib/app`: labels, hints,
  tooltips, dialogs, snack bars, labels for screen readers and the link's pairing text. Variable
  parts are method arguments, and the messages avoid plural forms (a count follows a colon), so no
  language needs rules for them.
- **What is not.** The names of the languages in choices and headers (`Language.nativeName`), the
  name Tradai, the licences page (Flutter's page and our legal text) and the text of the Android
  notification of the capture service. Messages that the conversation, link and pack code write
  (the `message` of a problem that is neither a missing pack nor the microphone, the `error` of a
  turn, the `problem` of the link, and the error of a pack) and the titles of the packs in
  `lib/catalog/catalog.dart` stay as they are, in English, because they carry the text of the
  underlying error or are catalog data. Flutter's own widgets (the back button's tooltip, the
  selection toolbar, the licence page) stay English too.
- **Names of languages in sentences.** `AppStrings.languageName(code)` gives the name of a language
  in the interface language ("Spanish", "español"); only the packs screen's heading uses it. The
  link screens show the other person's language as that person names it (`nativeName`), as before,
  and the translated sentences around it do not decline or inflect it (a label such as
  "Idioma: Español", an arrow).
- **Tests.** One test checks that every language defines every message, with the parts of the call
  in the text, and that the list of messages in the test is the list in `AppStrings`. Others cover
  `resolveInterfaceLanguage`, the settings file, and the app switching language with the setting
  and with the phone.

## Rationale

- **No new dependency:** the owner's rule of minimal dependencies and code ownership
  ([decision 0003](0003-minimal-dependencies-own-platform-code.md)); the project already owned a
  small table of strings (`UiStrings`).
- **The phone's language by default, a setting to override it:** the request of the owner for this
  change (2026-12-12).
- **Abstract class instead of maps:** a missing message is a compile error, and a message with
  arguments is a typed method.
- **Only the phone's primary locale:** it is what the request says. Rationale for using the other
  languages in the phone's list is not documented.
- **Translations:** written by Claude, following the register of the existing panel hints
  (informal in Spanish and Catalan, formal in French, German and Slovak). They have not been
  reviewed by native speakers (open questions).

## Alternatives considered

- **`flutter_localizations`, `intl` and `gen_l10n`:** rejected: a dependency
  ([decision 0003](0003-minimal-dependencies-own-platform-code.md)). They would also translate
  Flutter's own widgets, which is what the first bullet of the consequences gives up.
- **Maps of strings keyed by an enum or a name, with `{placeholders}`:** rejected: a missing
  message or argument fails at run time, or in a test, not when compiling.
- **Setting the `locale` of `MaterialApp`:** rejected: without `flutter_localizations` Flutter's
  widgets have English text only, and a locale it cannot localize is not worth the risk.
- **Translating the messages of the conversation and link code:** deferred: they carry the text of
  exceptions, and a typed problem for each would change those layers (open questions).

## Consequences

- **A language of the app is also a language of the interface:** adding one to the catalog needs a
  class for it in `lib/ui/strings/` (the tests fail without it)
  ([workflow](../workflows/add-a-language.md)).
- A new text is a new member of `AppStrings` and of the list in `test/ui/strings_test.dart`, and a
  text in each of the six languages.
- Flutter's own widgets and the messages named above stay English on a phone in another language.
- Numbers use the decimal separator of the language (`AppStrings.decimal`).
