/// The texts that Flutter's own widgets show or have read out: the back
/// button, the copy and paste bar, dialogs, menus, lists that open and the
/// licences page. Flutter brings them in English; the package with the other
/// languages would be a dependency (decision 0030).
library;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:material_ui/material_ui.dart';

/// Gives the widgets below it the texts of the interface language.
///
/// Only the texts this app can show are here; dates, times and keyboard keys
/// stay English, and nothing in the app uses them.
class WidgetTexts extends DefaultMaterialLocalizations {
  const WidgetTexts._({
    required this.backButtonTooltip,
    required this.closeButtonTooltip,
    required this.modalBarrierDismissLabel,
    required this.copyButtonLabel,
    required this.cutButtonLabel,
    required this.pasteButtonLabel,
    required this.selectAllButtonLabel,
    required this.shareButtonLabel,
    required this.showMenuTooltip,
    required this.popupMenuLabel,
    required this.dialogLabel,
    required this.alertDialogLabel,
    required this.bottomSheetLabel,
    required this.licensesPageTitle,
    required this._collapse,
    required this._expand,
    required this._collapsed,
    required this._expanded,
  });

  /// The texts of the language [code]; Flutter's English ones for a language
  /// the app lacks.
  static MaterialLocalizations of(String code) =>
      _byLanguage[code] ?? const DefaultMaterialLocalizations();

  /// Provides the texts of the language [code] to `Localizations`.
  static LocalizationsDelegate<MaterialLocalizations> delegate(String code) =>
      _Delegate(code);

  @override
  final String backButtonTooltip;
  @override
  final String closeButtonTooltip;
  @override
  final String modalBarrierDismissLabel;
  @override
  final String copyButtonLabel;
  @override
  final String cutButtonLabel;
  @override
  final String pasteButtonLabel;
  @override
  final String selectAllButtonLabel;
  @override
  final String shareButtonLabel;
  @override
  final String showMenuTooltip;
  @override
  final String popupMenuLabel;
  @override
  final String dialogLabel;
  @override
  final String alertDialogLabel;
  @override
  final String bottomSheetLabel;
  @override
  final String licensesPageTitle;
  final String _collapse;
  final String _expand;
  final String _collapsed;
  final String _expanded;

  @override
  String get closeButtonLabel => closeButtonTooltip;
  @override
  String get menuDismissLabel => modalBarrierDismissLabel;
  @override
  String get scrimLabel => modalBarrierDismissLabel;
  @override
  String scrimOnTapHint(String modalRouteContentName) =>
      '$closeButtonTooltip: $modalRouteContentName';

  // A count follows a colon, so that no language needs plural forms.
  @override
  String licensesPackageDetailText(int licenseCount) =>
      '$licensesPageTitle: $licenseCount';

  @override
  String get expandedIconTapHint => _collapse;
  @override
  String get collapsedIconTapHint => _expand;
  @override
  String get expansionTileExpandedTapHint => _collapse;
  @override
  String get expansionTileCollapsedTapHint => _expand;
  // Flutter names these after the state before the tap and gives the text of
  // the state after it.
  @override
  String get expandedHint => _collapsed;
  @override
  String get collapsedHint => _expanded;

  static const Map<String, WidgetTexts> _byLanguage = {
    'es': WidgetTexts._(
      backButtonTooltip: 'Atrás',
      closeButtonTooltip: 'Cerrar',
      modalBarrierDismissLabel: 'Cerrar',
      copyButtonLabel: 'Copiar',
      cutButtonLabel: 'Cortar',
      pasteButtonLabel: 'Pegar',
      selectAllButtonLabel: 'Seleccionar todo',
      shareButtonLabel: 'Compartir',
      showMenuTooltip: 'Mostrar menú',
      popupMenuLabel: 'Menú emergente',
      dialogLabel: 'Cuadro de diálogo',
      alertDialogLabel: 'Alerta',
      bottomSheetLabel: 'Panel inferior',
      licensesPageTitle: 'Licencias',
      collapse: 'Contraer',
      expand: 'Desplegar',
      collapsed: 'Contraído',
      expanded: 'Desplegado',
    ),
    'fr': WidgetTexts._(
      backButtonTooltip: 'Retour',
      closeButtonTooltip: 'Fermer',
      modalBarrierDismissLabel: 'Fermer',
      copyButtonLabel: 'Copier',
      cutButtonLabel: 'Couper',
      pasteButtonLabel: 'Coller',
      selectAllButtonLabel: 'Tout sélectionner',
      shareButtonLabel: 'Partager',
      showMenuTooltip: 'Afficher le menu',
      popupMenuLabel: 'Menu contextuel',
      dialogLabel: 'Boîte de dialogue',
      alertDialogLabel: 'Alerte',
      bottomSheetLabel: 'Panneau inférieur',
      licensesPageTitle: 'Licences',
      collapse: 'Réduire',
      expand: 'Développer',
      collapsed: 'Réduit',
      expanded: 'Développé',
    ),
    'de': WidgetTexts._(
      backButtonTooltip: 'Zurück',
      closeButtonTooltip: 'Schließen',
      modalBarrierDismissLabel: 'Schließen',
      copyButtonLabel: 'Kopieren',
      cutButtonLabel: 'Ausschneiden',
      pasteButtonLabel: 'Einfügen',
      selectAllButtonLabel: 'Alles auswählen',
      shareButtonLabel: 'Teilen',
      showMenuTooltip: 'Menü anzeigen',
      popupMenuLabel: 'Pop-up-Menü',
      dialogLabel: 'Dialogfeld',
      alertDialogLabel: 'Hinweis',
      bottomSheetLabel: 'Bereich am unteren Rand',
      licensesPageTitle: 'Lizenzen',
      collapse: 'Einklappen',
      expand: 'Ausklappen',
      collapsed: 'Eingeklappt',
      expanded: 'Ausgeklappt',
    ),
    'ca': WidgetTexts._(
      backButtonTooltip: 'Enrere',
      closeButtonTooltip: 'Tanca',
      modalBarrierDismissLabel: 'Tanca',
      copyButtonLabel: 'Copia',
      cutButtonLabel: 'Retalla',
      pasteButtonLabel: 'Enganxa',
      selectAllButtonLabel: 'Selecciona-ho tot',
      shareButtonLabel: 'Comparteix',
      showMenuTooltip: 'Mostra el menú',
      popupMenuLabel: 'Menú emergent',
      dialogLabel: 'Quadre de diàleg',
      alertDialogLabel: 'Alerta',
      bottomSheetLabel: 'Tauler inferior',
      licensesPageTitle: 'Llicències',
      collapse: 'Replega',
      expand: 'Desplega',
      collapsed: 'Replegat',
      expanded: 'Desplegat',
    ),
    'sk': WidgetTexts._(
      backButtonTooltip: 'Späť',
      closeButtonTooltip: 'Zavrieť',
      modalBarrierDismissLabel: 'Zavrieť',
      copyButtonLabel: 'Kopírovať',
      cutButtonLabel: 'Vystrihnúť',
      pasteButtonLabel: 'Prilepiť',
      selectAllButtonLabel: 'Vybrať všetko',
      shareButtonLabel: 'Zdieľať',
      showMenuTooltip: 'Zobraziť ponuku',
      popupMenuLabel: 'Kontextová ponuka',
      dialogLabel: 'Dialógové okno',
      alertDialogLabel: 'Upozornenie',
      bottomSheetLabel: 'Dolný panel',
      licensesPageTitle: 'Licencie',
      collapse: 'Zbaliť',
      expand: 'Rozbaliť',
      collapsed: 'Zbalené',
      expanded: 'Rozbalené',
    ),
    'it': WidgetTexts._(
      backButtonTooltip: 'Indietro',
      closeButtonTooltip: 'Chiudi',
      modalBarrierDismissLabel: 'Chiudi',
      copyButtonLabel: 'Copia',
      cutButtonLabel: 'Taglia',
      pasteButtonLabel: 'Incolla',
      selectAllButtonLabel: 'Seleziona tutto',
      shareButtonLabel: 'Condividi',
      showMenuTooltip: 'Mostra menu',
      popupMenuLabel: 'Menu a comparsa',
      dialogLabel: 'Finestra di dialogo',
      alertDialogLabel: 'Avviso',
      bottomSheetLabel: 'Riquadro inferiore',
      licensesPageTitle: 'Licenze',
      collapse: 'Comprimi',
      expand: 'Espandi',
      collapsed: 'Compresso',
      expanded: 'Espanso',
    ),
    'nl': WidgetTexts._(
      backButtonTooltip: 'Terug',
      closeButtonTooltip: 'Sluiten',
      modalBarrierDismissLabel: 'Sluiten',
      copyButtonLabel: 'Kopiëren',
      cutButtonLabel: 'Knippen',
      pasteButtonLabel: 'Plakken',
      selectAllButtonLabel: 'Alles selecteren',
      shareButtonLabel: 'Delen',
      showMenuTooltip: 'Menu tonen',
      popupMenuLabel: 'Pop-upmenu',
      dialogLabel: 'Dialoogvenster',
      alertDialogLabel: 'Melding',
      bottomSheetLabel: 'Paneel onderaan',
      licensesPageTitle: 'Licenties',
      collapse: 'Samenvouwen',
      expand: 'Uitvouwen',
      collapsed: 'Samengevouwen',
      expanded: 'Uitgevouwen',
    ),
    'ru': WidgetTexts._(
      backButtonTooltip: 'Назад',
      closeButtonTooltip: 'Закрыть',
      modalBarrierDismissLabel: 'Закрыть',
      copyButtonLabel: 'Копировать',
      cutButtonLabel: 'Вырезать',
      pasteButtonLabel: 'Вставить',
      selectAllButtonLabel: 'Выбрать всё',
      shareButtonLabel: 'Поделиться',
      showMenuTooltip: 'Показать меню',
      popupMenuLabel: 'Всплывающее меню',
      dialogLabel: 'Диалоговое окно',
      alertDialogLabel: 'Оповещение',
      bottomSheetLabel: 'Нижняя панель',
      licensesPageTitle: 'Лицензии',
      collapse: 'Свернуть',
      expand: 'Развернуть',
      collapsed: 'Свёрнуто',
      expanded: 'Развёрнуто',
    ),
    'uk': WidgetTexts._(
      backButtonTooltip: 'Назад',
      closeButtonTooltip: 'Закрити',
      modalBarrierDismissLabel: 'Закрити',
      copyButtonLabel: 'Копіювати',
      cutButtonLabel: 'Вирізати',
      pasteButtonLabel: 'Вставити',
      selectAllButtonLabel: 'Вибрати все',
      shareButtonLabel: 'Поділитися',
      showMenuTooltip: 'Показати меню',
      popupMenuLabel: 'Спливне меню',
      dialogLabel: 'Діалогове вікно',
      alertDialogLabel: 'Сповіщення',
      bottomSheetLabel: 'Нижня панель',
      licensesPageTitle: 'Ліцензії',
      collapse: 'Згорнути',
      expand: 'Розгорнути',
      collapsed: 'Згорнуто',
      expanded: 'Розгорнуто',
    ),
  };
}

class _Delegate extends LocalizationsDelegate<MaterialLocalizations> {
  const _Delegate(this.code);

  final String code;

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture(WidgetTexts.of(code));

  @override
  bool shouldReload(_Delegate old) => old.code != code;
}
