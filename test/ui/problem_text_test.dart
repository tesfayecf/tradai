import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/link/link_service.dart';
import 'package:tradai/ui/problem_text.dart';
import 'package:tradai/ui/strings/app_strings.dart';

void main() {
  final languages = [for (final l in Catalog.languages) l.code];

  test('every problem has a text of its own in every language', () {
    for (final code in languages) {
      final strings = AppStrings.forLanguage(code);
      final texts = {
        for (final kind in ProblemKind.values) problemText(strings, kind),
        for (final problem in LinkProblem.values)
          linkProblemText(strings, problem),
      };
      expect(
        texts,
        hasLength(ProblemKind.values.length + LinkProblem.values.length),
        reason: code,
      );
    }
  });

  test('no language shows the English text', () {
    final english = AppStrings.forLanguage('en');
    for (final code in languages.where((c) => c != 'en')) {
      final strings = AppStrings.forLanguage(code);
      for (final kind in ProblemKind.values) {
        expect(problemText(strings, kind), isNot(problemText(english, kind)));
      }
      for (final problem in LinkProblem.values) {
        expect(
          linkProblemText(strings, problem),
          isNot(linkProblemText(english, problem)),
        );
      }
    }
  });
}
