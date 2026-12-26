# Seven gaps between the packages, closed in the core

Written 2026-12-26 for whoever builds the pages on the iPhone and on Android. Tests are in the shared core; no page and no Bluetooth code was
touched. The texts are in [`core-gaps-strings.md`](core-gaps-strings.md).

Analysis migration required: no, for all. No migration number was used. New stored things: the answers to offers and the link from a medication to its
journal entry (race records, kinds `offerAnswer` and `medicationLink`), the yes or no for past weather (setting `weather.past`). All are in the backup.

## 4. "No, thanks" is kept

Swift: `OfferAnswers`. Android: `offers.read {offer}` gives `answer` (`yes`, `no` or nothing), `offers.answer {offer, answer}` with `yes`, `no` or `open`.

An answer lies in the store and comes along in a backup, so a new phone does not ask again. Names in use: `medication.journal`, `runWalk`, `strengthTest`.
`studio.runWalk.offer` and `studio.strengthTest.offer` say `declined` when the wearer said no. A page may use a name of its own (letters, digits, dots). A name is
stored, so never change one.

Declining ends the asking and nothing else: what was offered can still be found where it belongs. Ask by itself only while there is no answer.
Offers that keep their own answer stay as they are: the suggestions of the week, a changed threshold, a trip.
