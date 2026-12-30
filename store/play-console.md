# Answers for the Google Play Console

What to enter on each form before the first release, and why each answer is true. Checked against the
0.6.0 build on 2026-12-26. Check the answers again when the app starts to store, send or request
something new; the [privacy policy](../docs/privacy/index.html) has to change with them.

"Your call" marks an answer that only the owner can give.

## Before anything else

| What | Why |
| --- | --- |
| Create the app as **Paid** | A free app can never become paid ([decision 0034](../_agents/decisions/0034-a-price-on-google-play-first-ads-perhaps-later.md)) |
| Publish the privacy policy as a web page | Play needs a public address that is not a PDF and that visitors cannot edit. GitHub Pages can serve the `docs/` folder: Settings → Pages → `master`, `/docs`. The address is then `https://tesfayecf.github.io/tradai/privacy/` |
| Show the privacy policy inside the app | [Play requires](https://support.google.com/googleplay/android-developer/answer/10144311) a link or the text in the app as well. **Not done yet**: Settings has the licences and the source code, but no privacy policy |
| Sign the release with an upload key | The release build still uses the debug key, which Play does not accept |

## Create app

| Field | Answer |
| --- | --- |
| App name | `Tradai: Offline Translator` (26 of 30 characters). "Translator" matters: a search for the name alone finds trading apps |
| Default language | English (United States) |
| App or game | App |
| Free or paid | Paid |
| Developer Program Policies, US export laws | Read and accept. The app has its own encryption (X25519 and ChaCha20-Poly1305) for linking two phones, so read the export declaration with that in mind. **Your call** |

## Store listing

**Short description** (71 of 80 characters)

> Two people, two languages, one phone. Works offline after one download.

**Full description**

> Put the phone on the table between you. Each person gets half of the screen, facing them, and speaks their own language. Tradai writes down what you say, translates it and says it aloud in the other language.
>
> WORKS WITHOUT INTERNET
> Download the languages you need once, on Wi-Fi. After that, Tradai recognizes, translates and speaks on the phone itself, on a plane, in the mountains or abroad without data.
>
> HANDS-FREE
> Tap once to start. After each translation, the other person's half listens by itself, so the conversation goes back and forth.
>
> AUTOMATIC MODE
> Choose up to three languages and just talk, one at a time. Tradai finds out which of them it hears and says the translation.
>
> TWO PHONES
> Link two phones on the same Wi-Fi network or a hotspot. Each person speaks to their own phone and hears the other in their headphones. The phones talk to each other directly, encrypted, with no server in between.
>
> PRIVATE
> No account, no ads, no analytics. Your voice never leaves your phone.
>
> TEN LANGUAGES, IN ANY PAIR
> English, Spanish, Catalan, Slovak, French, German, Italian, Dutch, Russian and Ukrainian. Dutch and Ukrainian speech is recognized less accurately than the others.
>
> GOOD TO KNOW
> A pair of languages takes between about 500 MB and 900 MB of storage. Translations are made by a computer and can be wrong: do not rely on them for medical, legal or safety matters.
>
> Tradai is open source (GPL): github.com/tesfayecf/tradai.

**Images**: [`play/`](play/) has the icon, the feature graphic and six phone screenshots in the sizes
Play asks for.

**Category**: Tools (where Google Translate is) or Travel & Local. **Your call**; Tools is suggested.

**Contact details**: an email address is required, and everyone can see it. **Your call**; an address
made for the app keeps a personal one private.

## App content

| Declaration | Answer | Why |
| --- | --- | --- |
| Privacy policy | The address above | |
| Ads | No, the app has no ads | No ad code; the built app does not request the advertising ID permission |
| App access | All functionality is available without special access | No sign-in. Add the note for reviewers below |
| Advertising ID | No | As above |
| Target audience | 13–15, 16–17, 18 and over | Not aimed at children. Including an age under 13 brings in the Families policy |
| News app | No | |
| Government app | No | |
| Financial features | None | |
| Health features | None | |
| Sensitive permissions | None expected | The app asks for the microphone, notifications, network access and a wake lock. No location, contacts, SMS, call log or all-files access |

**Note for reviewers**

> The app needs language packs before it can translate. On first launch, tap the download button between the two halves, then "Download all" (about 485 MB for Spanish and English). Then tap the microphone in the lower half and speak English. No account is needed.

## Data Safety

| Question | Answer |
| --- | --- |
| Does your app collect or share any of the required user data types? | **No** |

The form ends there. This is what the answer rests on, with
[Google's definitions](https://support.google.com/googleplay/android-developer/answer/10787469):
"collect" means sending data off the phone.

| Data | What happens to it | Why it is not declared |
| --- | --- | --- |
| Voice | Processed in memory on the phone; never saved or sent | Processed only on the device |
| What was said, on one phone | Kept in memory until the app closes | Processed only on the device |
| What was said, on two linked phones | Sent as text to the other phone, encrypted, with no server | End-to-end encrypted: only the two people can read it |
| Settings | Saved on the phone | Not sent by the app |
| Pack downloads | GitHub and Hugging Face see an IP address and a file name | The app sends no user data |
| Phone model, language and a random number | Announced on the local network while the link screen is open | **The one to think about.** It leaves the phone unencrypted, but it names no person, and the number is new every time the screen opens, so it does not identify the phone |

## Foreground service: microphone

| Field | Answer |
| --- | --- |
| Type | Microphone |
| Use case | Background audio access (the preset for recording voice) |

**Description**

> Tradai is a conversation translator. After the user taps a microphone button, it listens to the conversation, translates it on the device and speaks the translation. The microphone service runs only while the app is listening, and keeps it listening if the user switches to another app or the screen turns off during a conversation. The notification "Tradai is listening" is shown the whole time. It stops when the user stops listening or closes the app. No audio is saved or sent off the device.

**If the task is delayed**

> The user has just tapped the button and starts to speak at once. The first words would be lost, and the translation would be wrong or missing.

**If the task is interrupted**

> The rest of the sentence is lost in the middle of a conversation between two people. The user has to tap the button again and repeat what was said.

**Video** (still to record; an unlisted YouTube link is enough). About 30 seconds, on a phone with the packs
installed:

1. Open Tradai. Show both halves, not listening.
2. Tap the microphone in the lower half. Android asks for the microphone the first time: allow it.
3. Say "Good morning, where is the station?". Show the caption, the translation, and let it be heard.
4. While it listens again, go to the home screen and pull down the notifications to show "Tradai is
   listening".
5. Tap the notification to return, then tap the button to stop. Show that the notification is gone.

## Content rating

Category: **Utility, Productivity, Communication, or Other**. The exact wording of the questions
appears only in the Console; these are the subjects they cover.

| Subject | Answer | Why |
| --- | --- | --- |
| Violence, blood, fear | No | |
| Sexual content, nudity | No | |
| Bad language | No | The app has none of its own. It translates what people say |
| Drugs, alcohol, tobacco | No | |
| Gambling, real or simulated | No | |
| Can users interact or exchange content? | **Yes** | Two linked phones exchange the text of the conversation. "No" would be easier, but a wrong answer can get the app removed |
| If asked: with strangers, or in public? | No | Only two phones on the same network, after both people compare a six-digit code |
| Is the user's location shared with others? | No | |
| Can users buy digital goods? | No | The app itself is bought; there is nothing to buy inside |

## Being a trader in the European Union

Selling the app probably makes the owner a "trader" under EU law, and Google
[shows the full address](https://support.google.com/googleplay/android-developer/answer/13628312) of
personal accounts that earn money. Press reports from November 2026 say that every developer must
declare their status by 1 February 2027 and that traders' addresses and phone numbers become public on
1 March 2027. Read the current text in the Console before paying for the account: an organization account
or a business address keeps a home address off the store. **Your call.**
