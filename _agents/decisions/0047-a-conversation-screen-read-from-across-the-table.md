# 0047: A conversation screen read from across the table

- **Status:** Accepted
- **Date:** 2026-12-27

## Context

The text is what people need and it had the least room: of each half of a 360 × 740 dp screen (326 dp),
110 dp showed text, and with one short sentence the newest translation was cut through its first line.
On a 320 × 568 dp phone 32 dp were left. The bar between the halves had five icons without a name, both
halves showed the same large stop button while the app spoke, and only dark colours existed, while people
use the app outdoors. The project owner asked to make the app "look better" and "more robust"; the brief of
the owner's session (2026-12-27) named these six points.

## Decision

**The newest translation is always whole** (`lib/ui/conversation_list.dart`, `conversation_view.dart`)

- The list stays reversed, anchored at its bottom edge. Its resting offset is computed while it is laid
  out: 0 when the newest turn fits, otherwise the offset that puts the top of that turn at the top of
  the list, also while sentences are still arriving.
- A turn that does not fit first becomes smaller: down to 65 % of the size asked for, but between 22 and 34
  (26 is normal), and smaller still, down to 18, only where not even three lines would fit. Below that
  it scrolls: `ConversationController.spoken` says which sentence is played and for how long, and the list
  turns the page when the voice reaches a line that is not in view. One spoken line stays in view.
- No line of text is drawn in half: whatever the size, the scroll position or the font, a line that an edge
  would cut is hidden and the background fades between two lines (`RenderWholeLines`). No word is broken in
  two either; the text shrinks instead.
- People can scroll back; the next turn returns to the newest.

**Room for text once people talk**

- Nothing said yet: the language of the half in its middle and a button of 80 dp. After the first turn: a
  button of 64 dp, with the language and the mute button beside it instead of above the text, and the hint
  in one line above it, where no hand covers it. The text gets 209 dp instead of 110 on 360 × 740 dp, 125 dp instead of 32 on
  320 × 568 dp.
- Earlier turns are small, without a background, and in one half show only that half's language: the
  other half shows the other one. The linked and the automatic conversation, one screen for one or for
  everybody, still show both.
- Of the words being recognized the last ones show, in two lines at most (four on a whole screen), so that
  the question being answered stays in view. In a half lower than 290 dp, or with larger text, they
  take the place of the hint, in one line, and nothing moves.
- At 200 % text the translation grows as asked; hint, language and earlier turns grow to 150 % at most.

**Whose moment it is.** The half that is listened to is tinted and framed in the primary colour with a filled
microphone; the half that is spoken to, in the tertiary colour with the stop button; a half that only looks on
has neither, and a pale microphone with an edge. The half whose words are being spoken says "The other person
hears your words". `ConversationController.tap` is unchanged: a tap on either button interrupts.

**The bar between the halves** has two symbols, swap and menu; the menu lists the automatic mode and the link
with a line that says what each is for, the language packs with the number that is missing, and the settings.
The number is on the menu button too. The bar belongs to neither half, so its two symbols look the same upside
down; what it opens is upright for the person at the bottom, as all other screens are, and in the
interface language. The person opposite needs none of it: their language, mute, copy, replay and the button for
missing packs are in their own half, in their language and the right way up.

**Text size** (`AppSettings.textSize`): normal, large (1.35 times) and very large (1.8 times), on top of the
phone's own text size, for the newest turn in all three conversations.

**Holding a text copies it**: the translation or the original, whichever is held. "Copied" appears on the
turn itself, in that half's language and orientation, not in a snack bar, which would be upside down for one of
the two. A tap on a turn plays it again.

**Light and dark** (`tradaiTheme`, `AppSettings.theme`): the app follows the phone, and a setting overrides it.
The newest translation has a contrast of 9 to 1 or more in both. `test/app/theme_test.dart` computes the
contrast of every pair of colours the screens use: 4.5 to 1 for text, 3 to 1 for controls (WCAG 2.2, AA).
Android shows the same background before the first frame (`values/colors.xml`, `values-night/colors.xml`), and
the icons of the status bar contrast with it.

## Rationale

- The six points are the brief's; the ways chosen are the implementing agent's design reasoning, checked on
  rendered pictures at 360 × 740 and 320 × 568 dp, at 100 and 200 % text and in the longest language, not
  with people or on a phone ([open questions](../memory/open-questions.md)).
- **Three lines**: a short sentence needs two or three, and one that has to be scrolled is not read at a glance.
- **Pages instead of a steady scroll**: text that stands still is easier to read than text that moves.
- **Swap stays visible**: when the phone lies the wrong way round it is needed before anything is said.
  Settings, packs and the two other modes are not needed while people talk.
- **An override for the colours**: phones are often set to dark for good, and light colours are easier to read
  in the sun; changing the whole phone for that takes more steps than one setting of the app.

## Alternatives considered

- **Names on the icons the first time only:** a newcomer who misses it once is lost again, and the bar has no
  room for five names in ten languages.
- **A menu that turns to the person who opens it:** the phone cannot know who taps the bar, and what the menu
  opens is upright for one person anyway.
- **The newest turn in a scroll view of its own, the earlier ones in another:** simpler, but a long
  translation would leave no place to drag the earlier turns back.
- **Showing an older turn whole or not at all:** calmer, but a long answer would then hide the question
  altogether. Hiding single lines does both.

## Consequences

- `tool/e2e/run.sh` finds a turn by its number (the semantics identifier `turn-<id>`, a resource id on
  Android): counting matching labels no longer works, as earlier turns show one language.
- A widget that adds text to the list needs nothing special; one that draws text without a `RenderParagraph`
  is not seen by `RenderWholeLines`.
- A new colour pair on a screen belongs in the contrast test.
- `lib/ui/link_screen.dart` and `automatic_screen.dart` share the list, the turns and the button, with the large
  button.
