# Everyday package: texts of the core, English and German

The English text is the catalogue key (`CatalogPhrase.key`). The core falls back to it until the key is in
`Strand/Resources/Localizable.xcstrings`. `%lld`, `%.1f` and `%@` are filled in; the order stays. "in catalogue"
marks a key that already exists there with the German text shown, so nothing is to add. No text uses a dash as
punctuation.

The other languages of the app are open. "Charge", "AgeLess" and "Forgecore" stay as they are, as elsewhere in the app.

## Forgecore (energy battery)

| Id | English (key) | German | Note |
|---|---|---|---|
| `battery.title` | Forgecore | Forgecore | the name, never translated |
| `battery.what` | What you have left for today | So viel hast du heute noch |  |
| `battery.estimate` | An estimate from your sleep, Charge, pulse and stress. It does not measure how you feel. | Eine Schätzung aus deinem Schlaf, Charge, Puls und Stress. Sie misst nicht, wie du dich fühlst. |  |
| `battery.value` | %lld of 100 | %lld von 100 |  |
| `battery.morning` | %lld after waking | %lld nach dem Aufwachen |  |
| `battery.bedtime` | About %lld at bedtime if the rest of the day stays calm | Etwa %lld zur Schlafenszeit, wenn der Rest des Tages ruhig bleibt |  |
| `battery.cause.awake` | Time awake | Zeit wach |  |
| `battery.cause.load` | Training and moving | Training und Bewegung |  |
| `battery.cause.stress` | Stress | Stress | in catalogue |
| `battery.cause.quiet` | Quiet time | Ruhige Zeit |  |
| `battery.cause.nap` | Nap | Nickerchen | in catalogue |
| `battery.gaps` | No pulse for about %.1f hours today. Only the time itself is counted for them. | Heute fehlt der Puls für etwa %.1f Stunden. Dafür zählt nur die Zeit selbst. |  |
| `battery.belowCharge` | Charge says your body recovered well. This value also counts your sleep, and there was little of it in the last nights. | Charge sagt, dass sich dein Körper gut erholt hat. Dieser Wert zählt auch deinen Schlaf, und der war in den letzten Nächten kurz. |  |
| `battery.aboveCharge` | Charge is low, but you have slept. This value counts both, so it starts higher than Charge. | Charge ist niedrig, aber du hast geschlafen. Dieser Wert zählt beides und startet deshalb höher als Charge. |  |
| `battery.training` | Training uses some of it. That is what it is there for. | Training nutzt etwas davon. Dafür ist die Energie da. |  |
| `battery.noStress` | Stress is not counted yet. It needs some more days with your strap to know your calm pulse. | Stress zählt noch nicht mit. Es braucht noch einige Tage mit deinem Strap, um deinen ruhigen Puls zu kennen. |  |
| `battery.maximum` | Your pulse reached %lld, more than the maximum in your profile. This page counts with the measured value. | Dein Puls hat %lld erreicht, mehr als das Maximum in deinem Profil. Diese Seite rechnet mit dem gemessenen Wert. |  |
| `battery.phase.after` | After training | Nach dem Training |  |
| `battery.missing` | Not enough data yet | Noch nicht genug Daten | in catalogue |
| `battery.missing.night` | It starts with a night. Wear your strap while you sleep. | Es beginnt mit einer Nacht. Trage deinen Strap im Schlaf. |  |
| `battery.missing.charge` | Last night has no Charge yet. | Für die letzte Nacht gibt es noch kein Charge. |  |
| `battery.missing.readings` | Your strap measured too little since you woke up. | Dein Strap hat seit dem Aufwachen zu wenig gemessen. |  |
| `battery.missing.lastNight` | Your last night was probably not recorded. | Deine letzte Nacht wurde wahrscheinlich nicht aufgezeichnet. |  |

## Meal plan

| Id | English (key) | German | Note |
|---|---|---|---|
| `mealPlan.title` | Meals for the rest of today | Mahlzeiten für den Rest des Tages |  |
| `mealPlan.shopping` | Shopping list | Einkaufsliste |  |
| `mealPlan.shoppingNote` | Salt and pots you have already cooked are not on the list. | Salz und Töpfe, die du schon gekocht hast, stehen nicht auf der Liste. |  |
| `mealPlan.estimate` | The values come from a food table and can differ from what is on your plate. | Die Werte stammen aus einer Lebensmitteltabelle und können von dem abweichen, was auf deinem Teller liegt. |  |
| `mealPlan.allergy` | If you have an allergy, read the packages. Traces and changed products are not known here. | Wenn du eine Allergie hast, lies die Packungen. Spuren und geänderte Produkte sind hier nicht bekannt. |  |
| `mealPlan.fits` | With these meals the day meets your goal. | Mit diesen Mahlzeiten erreicht der Tag dein Ziel. |  |
| `mealPlan.short` | This is the closest plan. It does not quite meet your goal. | Das ist der nächstbeste Plan. Er erreicht dein Ziel nicht ganz. |  |
| `mealPlan.over` | With these meals the day comes out above your goal. You can keep them, change a portion or plan again. | Mit diesen Mahlzeiten liegt der Tag über deinem Ziel. Du kannst sie behalten, eine Portion ändern oder neu planen. |  |
| `mealPlan.empty` | Nothing is planned yet. | Noch nichts geplant. |  |
| `mealPlan.done` | You have eaten what your goal asks for today. | Du hast gegessen, was dein Ziel für heute vorsieht. |  |
| `mealPlan.fastingUntil` | You are fasting until %@. No meal is planned before that. | Du fastest bis %@. Vorher wird keine Mahlzeit geplant. |  |
| `mealPlan.fasting` | You are fasting. Meals can be planned when the fast is over. | Du fastest. Mahlzeiten lassen sich planen, wenn das Fasten vorbei ist. |  |
| `mealPlan.fastingDay` | This is a fasting day in your plan. No meal is planned. | Das ist ein Fastentag in deinem Plan. Es wird keine Mahlzeit geplant. |  |
| `mealPlan.dayOver` | The usual meal times of today are over. You can still pick a meal to plan, or plan tomorrow. | Die üblichen Essenszeiten für heute sind vorbei. Du kannst trotzdem eine Mahlzeit auswählen oder morgen planen. |  |
| `mealPlan.mealsEaten` | All meals of the day are eaten. About %lld kcal are still missing. You can pick a meal to plan one more. | Alle Mahlzeiten des Tages sind gegessen. Es fehlen noch etwa %lld kcal. Du kannst eine Mahlzeit auswählen, um noch eine zu planen. |  |
| `mealPlan.conflict.holds` | This holds something you leave out. Pick another dish. | Darin ist etwas, das du weglässt. Wähle ein anderes Gericht. |  |
| `mealPlan.conflict.unknown` | It is not known whether this holds something you leave out. | Es ist nicht bekannt, ob darin etwas ist, das du weglässt. |  |
| `mealPlan.unmatched` | No food is known by “%@”, so nothing is left out for it. Try another word. | Unter „%@“ ist kein Lebensmittel bekannt, dafür wird also nichts weggelassen. Versuche ein anderes Wort. |  |
| `mealPlan.nothingSuits` | No dish suits what is left of the day and what you leave out. A dish of your own or fewer exclusions would help. | Kein Gericht passt zum Rest des Tages und zu dem, was du weglässt. Ein eigenes Gericht oder weniger Ausschlüsse würden helfen. |  |
| `mealPlan.noGoal` | A plan needs a calorie goal. Set one on the food page. | Ein Plan braucht ein Kalorienziel. Lege es auf der Essensseite fest. |  |
| `mealPlan.noFoodTable` | The food table could not be read. Try again later. | Die Lebensmitteltabelle war nicht lesbar. Versuche es später noch einmal. |  |
| `mealPlan.missingBoth` | This is the closest plan. About %lld kcal and %lld g of protein are still missing. | Das ist der nächstbeste Plan. Es fehlen noch etwa %lld kcal und %lld g Eiweiß. |  |
| `mealPlan.missingKcal` | This is the closest plan. About %lld kcal are still missing. | Das ist der nächstbeste Plan. Es fehlen noch etwa %lld kcal. |  |
| `mealPlan.missingProtein` | This is the closest plan. About %lld g of protein are still missing. | Das ist der nächstbeste Plan. Es fehlen noch etwa %lld g Eiweiß. |  |
| `mealPlan.unknownOne` | One of your own dishes is left out because it is not known what is in it. | Eines deiner eigenen Gerichte wird weggelassen, weil nicht bekannt ist, was darin ist. |  |
| `mealPlan.unknown` | %lld of your own dishes are left out because it is not known what is in them. | %lld deiner eigenen Gerichte werden weggelassen, weil nicht bekannt ist, was darin ist. |  |
| `mealPlan.lifted` | Your own goal is lower. No plan is made for less than %lld kcal a day. | Dein eigenes Ziel liegt niedriger. Für weniger als %lld kcal am Tag wird kein Plan gemacht. |  |
| `mealPlan.same` | This is still the closest plan. Another dish or a dish of your own can change it. | Das ist weiterhin der nächstbeste Plan. Ein anderes oder ein eigenes Gericht kann ihn ändern. |  |
| `mealPlan.fromPlan.vegetarian` | Your diet plan is vegetarian. That counts here too. | Dein Ernährungsplan ist vegetarisch. Das gilt auch hier. |  |
| `mealPlan.fromPlan.vegan` | Your diet plan is vegan. That counts here too. | Dein Ernährungsplan ist vegan. Das gilt auch hier. |  |
| `mealPlan.fromPlan.pescatarian` | Your diet plan has fish but no meat. That counts here too. | Dein Ernährungsplan enthält Fisch, aber kein Fleisch. Das gilt auch hier. |  |
| `mealPlan.diet.vegetarian` | Vegetarian | Vegetarisch | in catalogue |
| `mealPlan.diet.vegan` | Vegan | Vegan | in catalogue |
| `mealPlan.diet.gluten` | No gluten | Ohne Gluten |  |
| `mealPlan.diet.milk` | No milk | Ohne Milch |  |
| `mealPlan.diet.nuts` | No nuts | Ohne Nüsse |  |
| `mealPlan.diet.pork` | No pork | Ohne Schwein |  |
| `mealPlan.diet.fish` | No fish | Ohne Fisch |  |
| `mealPlan.source.meal` | Your meal | Deine Mahlzeit |  |
| `mealPlan.source.pot` | Your pot | Dein Topf |  |
| `mealPlan.source.favourite` | Your favourite | Dein Favorit |  |
| `mealPlan.source.recipe` | Recipe | Rezept |  |
| `mealPlan.portion` | 1 portion | 1 Portion | in catalogue |
| `mealPlan.portions` | %@ portions | %@ Portionen |  |
| `mealPlan.minutes` | %lld min | %lld Min. | in catalogue |
| `mealPlan.refusal.gone` | This dish does not exist any more. Pick another one. | Dieses Gericht gibt es nicht mehr. Wähle ein anderes. |  |
| `mealPlan.refusal.eaten` | This meal is already in your food log. | Diese Mahlzeit steht schon in deinem Essensprotokoll. |  |
| `mealPlan.refusal.otherDay` | This meal is planned for another day. | Diese Mahlzeit ist für einen anderen Tag geplant. |  |
| `mealPlan.refusal.servings` | Pick between a quarter of a portion and ten portions. | Wähle zwischen einer Viertelportion und zehn Portionen. |  |
| `mealPlan.refusal.notSaved` | This could not be saved. Try again. | Das konnte nicht gespeichert werden. Versuche es noch einmal. |  |

## Amounts

| Id | English (key) | German | Note |
|---|---|---|---|
| `amount.kg` | %@ kg | %@ kg | in catalogue |
| `amount.g` | %@ g | %@ g | in catalogue |
| `amount.lb` | %lld lb | %lld lb |  |
| `amount.lbOz` | %lld lb %lld oz | %lld lb %lld oz |  |
| `amount.oz` | %@ oz | %@ oz |  |
| `amount.cup` | %@ cup | %@ Cup |  |
| `amount.cups` | %@ cups | %@ Cups |  |
| `amount.pieces` | %@ (%@) | %@ (%@) |  |
| `amount.tbsp` | %@ tbsp | %@ EL |  |
| `amount.tsp` | %@ tsp | %@ TL |  |
| `amount.flOz` | %@ fl oz | %@ fl oz |  |
| `amount.ml` | %@ ml | %@ ml |  |

## AgeLess with sliders

| Id | English (key) | German | Note |
|---|---|---|---|
| `ageSliders.title` | What if? | Was wäre, wenn? |  |
| `ageSliders.notReady` | The sliders need an AgeLess age first. | Für die Regler braucht es zuerst ein AgeLess-Alter. |  |
| `ageSliders.shownLater` | AgeLess averages about half a year, so the page would show the full change only about %lld weeks after that. | AgeLess mittelt etwa ein halbes Jahr. Die Seite würde die ganze Änderung also erst etwa %lld Wochen danach zeigen. |  |
| `ageSliders.model` | This is a calculation from studies of large groups. It cannot say what would happen to you, and it counts at your age today. | Das ist eine Rechnung aus Studien mit großen Gruppen. Sie kann nicht sagen, was bei dir passieren würde, und gilt für dein heutiges Alter. |  |
| `ageSliders.today` | Today your AgeLess age is %.1f. | Heute ist dein AgeLess-Alter %.1f. |  |
| `ageSliders.same` | With these values your AgeLess age would be %.1f, about the same as today. | Mit diesen Werten wäre dein AgeLess-Alter %.1f, etwa wie heute. |  |
| `ageSliders.younger` | With these values your AgeLess age would be %.1f, %.1f years younger than today. | Mit diesen Werten wäre dein AgeLess-Alter %.1f, %.1f Jahre jünger als heute. |  |
| `ageSliders.older` | With these values your AgeLess age would be %.1f, %.1f years older than today. | Mit diesen Werten wäre dein AgeLess-Alter %.1f, %.1f Jahre älter als heute. |  |
| `ageSliders.alreadyThere` | Your AgeLess age is already %.1f. | Dein AgeLess-Alter ist schon %.1f. |  |
| `ageSliders.wayOne` | An AgeLess age of %.1f would take at least one week of these steps, and then keeping them. | Ein AgeLess-Alter von %.1f würde mindestens eine Woche mit diesen Schritten brauchen, und danach müsstest du dabei bleiben. |  |
| `ageSliders.way` | An AgeLess age of %.1f would take at least %lld weeks of these steps, and then keeping them. | Ein AgeLess-Alter von %.1f würde mindestens %lld Wochen mit diesen Schritten brauchen, und danach müsstest du dabei bleiben. |  |
| `ageSliders.tooFar` | %.1f is further than a year of these steps would lead. The nearest would be %.1f, after about %lld weeks. | %.1f ist weiter, als ein Jahr mit diesen Schritten führen würde. Am nächsten käme %.1f, nach etwa %lld Wochen. |  |
| `ageSliders.nothing` | These measures would not make your AgeLess age any younger. | Diese Werte würden dein AgeLess-Alter nicht jünger machen. |  |
| `ageSliders.step.sleep` | Each week, %lld minutes more sleep a night than the week before | Jede Woche %lld Minuten mehr Schlaf pro Nacht als in der Woche davor |  |
| `ageSliders.step.regular` | Each week, go to bed and get up a little closer to the same times (%.1f points more regular) | Jede Woche etwas gleichmäßiger ins Bett gehen und aufstehen (%.1f Punkte regelmäßiger) |  |
| `ageSliders.step.steps` | Each week, about %lld steps a day more than the week before | Jede Woche etwa %lld Schritte am Tag mehr als in der Woche davor |  |
| `ageSliders.step.moderate` | Each week, %lld minutes more of moderate activity than the week before | Jede Woche %lld Minuten mehr moderate Bewegung als in der Woche davor |  |
| `ageSliders.step.vigorous` | Each week, %lld minutes more of vigorous activity than the week before | Jede Woche %lld Minuten mehr intensive Bewegung als in der Woche davor |  |
| `ageSliders.step.strength` | Each week, %lld minutes more of strength training than the week before | Jede Woche %lld Minuten mehr Krafttraining als in der Woche davor |  |
| `ageSliders.step.vo2max` | Regular endurance training: VO₂max about %.1f higher each month | Regelmäßiges Ausdauertraining: VO₂max jeden Monat etwa %.1f höher |  |
| `ageSliders.step.pulse` | Regular endurance training: sleeping heart rate about %.1f beats lower each month | Regelmäßiges Ausdauertraining: Puls im Schlaf jeden Monat etwa %.1f Schläge niedriger |  |
| `ageSliders.step.lean` | Lean mass %.1f points higher each month: lose fat slowly and keep strength training | Magermasse jeden Monat %.1f Punkte höher: langsam Fett abbauen und beim Krafttraining bleiben |  |
| `ageSliders.step.fatLb` | About %.1f lb less body fat each week, with strength training so the muscle stays | Jede Woche etwa %.1f lb weniger Körperfett, mit Krafttraining, damit die Muskeln bleiben |  |
| `ageSliders.step.fatKg` | About %.1f kg less body fat each week, with strength training so the muscle stays | Jede Woche etwa %.1f kg weniger Körperfett, mit Krafttraining, damit die Muskeln bleiben |  |
| `ageSliders.studied` | A study reached this pace | Dieses Tempo wurde in einer Studie erreicht |  |
| `ageSliders.estimated` | This pace is an estimate | Dieses Tempo ist geschätzt |  |

## Ingredients

| Id | English (key) | German | Note |
|---|---|---|---|
| `food.oats` | rolled oats | Haferflocken |  |
| `food.milletFlakes` | millet flakes | Hirseflocken |  |
| `food.buckwheat` | buckwheat | Buchweizen |  |
| `food.rice` | parboiled rice | Parboiled-Reis |  |
| `food.quinoa` | quinoa | Quinoa |  |
| `food.couscous` | couscous | Couscous |  |
| `food.pasta` | durum wheat pasta | Hartweizennudeln |  |
| `food.riceNoodles` | rice noodles | Reisnudeln |  |
| `food.riceCakes` | unsalted rice cakes | Reiswaffeln, ungesalzen |  |
| `food.bread` | wholemeal bread | Vollkornbrot |  |
| `food.ryeBread` | wholemeal rye bread | Roggenvollkornbrot |  |
| `food.tortilla` | wheat tortillas | Weizentortillas |  |
| `food.potato` | peeled potatoes | geschälte Kartoffeln |  |
| `food.sweetPotato` | sweet potatoes | Süßkartoffeln |  |
| `food.egg` | eggs | Eier |  |
| `food.milk` | low fat milk | fettarme Milch |  |
| `food.quark` | low fat quark | Magerquark |  |
| `food.skyr` | skyr | Skyr |  |
| `food.yoghurt` | low fat yoghurt | fettarmer Joghurt |  |
| `food.cottage` | cottage cheese | körniger Frischkäse |  |
| `food.creamCheese` | light cream cheese | leichter Frischkäse |  |
| `food.feta` | feta | Feta |  |
| `food.parmesan` | grated parmesan | geriebener Parmesan |  |
| `food.gouda` | light gouda | leichter Gouda |  |
| `food.butter` | butter | Butter |  |
| `food.soyDrink` | unsweetened soy drink | ungesüßter Sojadrink |  |
| `food.soyYoghurt` | unsweetened soy yoghurt alternative | ungesüßte Sojaalternative zu Joghurt |  |
| `food.tofu` | firm tofu | fester Tofu |  |
| `food.soyMince` | dry soy mince | trockenes Sojagranulat |  |
| `food.edamame` | shelled edamame | Edamamekerne |  |
| `food.chicken` | chicken breast | Hähnchenbrust |  |
| `food.turkey` | turkey breast | Putenbrust |  |
| `food.beef` | lean beef rump | mageres Rinderhüftfleisch |  |
| `food.beefMince` | very lean beef mince | sehr mageres Rinderhack |  |
| `food.pork` | pork fillet | Schweinefilet |  |
| `food.salmon` | salmon fillet | Lachsfilet |  |
| `food.smokedSalmon` | smoked salmon | Räucherlachs |  |
| `food.cod` | cod fillet | Kabeljaufilet |  |
| `food.tuna` | tuna in its own juice, drained | Thunfisch im eigenen Saft, abgetropft |  |
| `food.prawns` | frozen prawns | tiefgekühlte Garnelen |  |
| `food.redLentils` | red lentils | rote Linsen |  |
| `food.lentils` | canned lentils, drained | Linsen aus der Dose, abgetropft |  |
| `food.chickpeas` | canned chickpeas, drained | Kichererbsen aus der Dose, abgetropft |  |
| `food.kidney` | canned kidney beans, drained | Kidneybohnen aus der Dose, abgetropft |  |
| `food.hummus` | hummus | Hummus |  |
| `food.sweetcorn` | canned sweetcorn, drained | Mais aus der Dose, abgetropft |  |
| `food.tomatoCan` | canned peeled tomatoes | geschälte Tomaten aus der Dose |  |
| `food.tomato` | tomatoes | Tomaten |  |
| `food.pepper` | red pepper | rote Paprika |  |
| `food.cucumber` | cucumber | Gurke |  |
| `food.onion` | onion | Zwiebel |  |
| `food.springOnion` | spring onions | Frühlingszwiebeln |  |
| `food.carrot` | carrots | Möhren |  |
| `food.broccoli` | broccoli | Brokkoli |  |
| `food.greenBeans` | frozen green beans | tiefgekühlte grüne Bohnen |  |
| `food.peas` | frozen peas | tiefgekühlte Erbsen |  |
| `food.sugarPeas` | sugar snap peas | Zuckerschoten |  |
| `food.spinach` | frozen leaf spinach | tiefgekühlter Blattspinat |  |
| `food.lettuce` | lettuce | Kopfsalat |  |
| `food.courgette` | courgettes | Zucchini |  |
| `food.cabbage` | white cabbage | Weißkohl |  |
| `food.cauliflower` | cauliflower | Blumenkohl |  |
| `food.apple` | apple | Apfel |  |
| `food.pear` | pear | Birne |  |
| `food.banana` | banana | Banane |  |
| `food.raspberries` | raspberries | Himbeeren |  |
| `food.strawberries` | strawberries | Erdbeeren |  |
| `food.blueberries` | blueberries | Heidelbeeren |  |
| `food.avocado` | avocado | Avocado |  |
| `food.lemon` | lemon juice | Zitronensaft |  |
| `food.walnuts` | walnuts | Walnüsse |  |
| `food.almonds` | almonds | Mandeln |  |
| `food.peanutButter` | peanut butter without additives | Erdnussmus ohne Zusätze |  |
| `food.sunflower` | sunflower seeds | Sonnenblumenkerne |  |
| `food.pumpkinSeeds` | pumpkin seeds | Kürbiskerne |  |
| `food.linseed` | ground linseed | geschrotete Leinsamen |  |
| `food.chia` | chia seeds | Chiasamen |  |
| `food.sesame` | sesame seeds | Sesam |  |
| `food.coconutMilk` | coconut milk | Kokosmilch |  |
| `food.oil` | rapeseed oil | Rapsöl |  |
| `food.soySauce` | soy sauce | Sojasauce |  |
| `food.honey` | honey | Honig |  |
| `food.cocoa` | low fat cocoa powder | stark entöltes Kakaopulver |  |
| `food.salt` | salt | Salz |  |

## Recipes

The first row of a recipe is its name, the numbered ones are its steps.

| Id | English (key) | German | Note |
|---|---|---|---|
| `recipe.applePorridge` | Apple porridge with walnuts | Apfelporridge mit Walnüssen |  |
| `recipe.applePorridge.1` | Bring the oats and the milk to a gentle boil and stir for 5 minutes. | Haferflocken und Milch sanft aufkochen und 5 Minuten rühren. |  |
| `recipe.applePorridge.2` | Grate the apple and stir it in. Put the walnuts on top. | Den Apfel reiben und unterrühren. Die Walnüsse darüber geben. |  |
| `recipe.quarkBerries` | Quark with raspberries and oats | Quark mit Himbeeren und Haferflocken |  |
| `recipe.quarkBerries.1` | Stir the quark with a little water until it is smooth. | Den Quark mit etwas Wasser glatt rühren. |  |
| `recipe.quarkBerries.2` | Add the raspberries, the oats and the honey. | Himbeeren, Haferflocken und Honig dazugeben. |  |
| `recipe.skyrBanana` | Skyr with banana and almonds | Skyr mit Banane und Mandeln |  |
| `recipe.skyrBanana.1` | Slice the banana and chop the almonds. | Die Banane in Scheiben schneiden und die Mandeln hacken. |  |
| `recipe.skyrBanana.2` | Stir both into the skyr. | Beides unter den Skyr rühren. |  |
| `recipe.eggBread` | Scrambled eggs on wholemeal bread | Rührei auf Vollkornbrot |  |
| `recipe.eggBread.1` | Whisk the eggs with the salt and let them set in the oil over a low heat. | Die Eier mit dem Salz verquirlen und im Öl bei kleiner Hitze stocken lassen. |  |
| `recipe.eggBread.2` | Toast the bread, put the egg on it and serve with the sliced tomatoes. | Das Brot toasten, das Ei darauf geben und mit den Tomatenscheiben servieren. |  |
| `recipe.cottageBread` | Rye bread with cottage cheese and cucumber | Roggenbrot mit körnigem Frischkäse und Gurke |  |
| `recipe.cottageBread.1` | Spread the cottage cheese on the bread. | Den körnigen Frischkäse auf das Brot streichen. |  |
| `recipe.cottageBread.2` | Slice the cucumber and put it on top. Season with pepper. | Die Gurke in Scheiben schneiden und darauf legen. Mit Pfeffer würzen. |  |
| `recipe.overnightOats` | Overnight oats with raspberries | Haferflocken über Nacht mit Himbeeren |  |
| `recipe.overnightOats.1` | Stir the oats, the soy drink and the chia seeds in a jar and leave it in the fridge overnight. | Haferflocken, Sojadrink und Chiasamen in einem Glas verrühren und über Nacht in den Kühlschrank stellen. |  |
| `recipe.overnightOats.2` | Stir in the raspberries in the morning. In a hurry, 15 minutes of soaking will do. | Morgens die Himbeeren unterrühren. Wenn es schnell gehen soll, reichen 15 Minuten Quellzeit. |  |
| `recipe.tofuScramble` | Tofu scramble with pepper | Tofu-Pfanne mit Paprika |  |
| `recipe.tofuScramble.1` | Crumble the tofu with a fork. Dice the pepper and the onion. | Den Tofu mit einer Gabel zerbröseln. Paprika und Zwiebel würfeln. |  |
| `recipe.tofuScramble.2` | Fry the vegetables in the oil for 5 minutes, add the tofu and fry for another 5 minutes. | Das Gemüse 5 Minuten im Öl braten, den Tofu dazugeben und weitere 5 Minuten braten. |  |
| `recipe.tofuScramble.3` | Season with the salt and with turmeric or mild paprika powder. Eat it with the rice cakes. | Mit dem Salz und mit Kurkuma oder mildem Paprikapulver würzen. Dazu die Reiswaffeln essen. |  |
| `recipe.milletPear` | Millet porridge with pear | Hirsebrei mit Birne |  |
| `recipe.milletPear.1` | Bring the millet flakes and the soy drink to a gentle boil and stir for 3 minutes. | Hirseflocken und Sojadrink sanft aufkochen und 3 Minuten rühren. |  |
| `recipe.milletPear.2` | Dice the pear, stir it in and sprinkle with the sunflower seeds. | Die Birne würfeln, unterrühren und mit den Sonnenblumenkernen bestreuen. |  |
| `recipe.peanutBread` | Wholemeal bread with peanut butter and banana | Vollkornbrot mit Erdnussmus und Banane |  |
| `recipe.peanutBread.1` | Toast the bread and spread the peanut butter on it. | Das Brot toasten und mit dem Erdnussmus bestreichen. |  |
| `recipe.peanutBread.2` | Slice the banana and put it on top. | Die Banane in Scheiben schneiden und darauf legen. |  |
| `recipe.spinachOmelette` | Spinach omelette with feta | Spinatomelett mit Feta |  |
| `recipe.spinachOmelette.1` | Warm the spinach in a pan until its water has gone. | Den Spinat in einer Pfanne erwärmen, bis das Wasser verdampft ist. |  |
| `recipe.spinachOmelette.2` | Add the oil, pour the whisked eggs over the spinach and let them set over a low heat. | Das Öl dazugeben, die verquirlten Eier über den Spinat gießen und bei kleiner Hitze stocken lassen. |  |
| `recipe.spinachOmelette.3` | Crumble the feta over it and fold the omelette. | Den Feta darüber bröseln und das Omelett zusammenklappen. |  |
| `recipe.buckwheatBerries` | Buckwheat with blueberries | Buchweizen mit Heidelbeeren |  |
| `recipe.buckwheatBerries.1` | Rinse the buckwheat hot and simmer it in twice as much water for 15 minutes. | Den Buchweizen heiß abspülen und in der doppelten Menge Wasser 15 Minuten köcheln lassen. |  |
| `recipe.buckwheatBerries.2` | Let it cool a little and stir in the soy yoghurt alternative, the blueberries and the linseed. | Etwas abkühlen lassen und Sojaalternative, Heidelbeeren und Leinsamen unterrühren. |  |
| `recipe.salmonBread` | Rye bread with smoked salmon | Roggenbrot mit Räucherlachs |  |
| `recipe.salmonBread.1` | Spread the cream cheese on the bread. | Das Brot mit dem Frischkäse bestreichen. |  |
| `recipe.salmonBread.2` | Put the salmon and slices of cucumber on top. | Den Lachs und Gurkenscheiben darauf legen. |  |
| `recipe.lentilSoup` | Red lentil soup with carrots | Rote Linsensuppe mit Möhren |  |
| `recipe.lentilSoup.1` | Dice the onion and the carrots and fry them in the oil for 5 minutes. | Zwiebel und Möhren würfeln und 5 Minuten im Öl anbraten. |  |
| `recipe.lentilSoup.2` | Add the lentils, the tomatoes and 400 ml (1 2/3 cups) of water and simmer for 15 minutes. | Linsen, Tomaten und 400 ml Wasser dazugeben und 15 Minuten köcheln lassen. |  |
| `recipe.lentilSoup.3` | Season with the salt and with cumin. Blend it if you like it smooth. | Mit dem Salz und mit Kreuzkümmel würzen. Wer es cremig mag, püriert die Suppe. |  |
| `recipe.chickenRice` | Chicken with rice and broccoli | Hähnchen mit Reis und Brokkoli |  |
| `recipe.chickenRice.1` | Cook the rice as the pack says. | Den Reis nach Packung kochen. |  |
| `recipe.chickenRice.2` | Cut the chicken into strips and fry it in the oil for 6 to 8 minutes until it is cooked through. | Das Hähnchen in Streifen schneiden und 6 bis 8 Minuten im Öl braten, bis es ganz durch ist. |  |
| `recipe.chickenRice.3` | Steam the broccoli for 5 minutes. Season everything with the salt and the lemon juice. | Den Brokkoli 5 Minuten dämpfen. Alles mit Salz und Zitronensaft würzen. |  |
| `recipe.tunaPasta` | Pasta with tuna and tomatoes | Nudeln mit Thunfisch und Tomaten |  |
| `recipe.tunaPasta.1` | Cook the pasta as the pack says. | Die Nudeln nach Packung kochen. |  |
| `recipe.tunaPasta.2` | Dice the onion, fry it in the oil, add the tomatoes and simmer for 10 minutes. | Die Zwiebel würfeln, im Öl anbraten, die Tomaten dazugeben und 10 Minuten köcheln lassen. |  |
| `recipe.tunaPasta.3` | Stir in the tuna and season with pepper and oregano. | Den Thunfisch unterrühren und mit Pfeffer und Oregano würzen. |  |
| `recipe.beanChilli` | Bean chilli with sweetcorn and rice | Bohnenchili mit Mais und Reis |  |
| `recipe.beanChilli.1` | Cook the rice as the pack says. | Den Reis nach Packung kochen. |  |
| `recipe.beanChilli.2` | Dice the onion and the pepper and fry them in the oil for 5 minutes. | Zwiebel und Paprika würfeln und 5 Minuten im Öl anbraten. |  |
| `recipe.beanChilli.3` | Add the tomatoes, the beans, the sweetcorn and the salt, season with chilli and simmer for 15 minutes. | Tomaten, Bohnen, Mais und Salz dazugeben, mit Chili würzen und 15 Minuten köcheln lassen. |  |
| `recipe.beefPotatoes` | Beef with pepper and potatoes | Rindfleisch mit Paprika und Kartoffeln |  |
| `recipe.beefPotatoes.1` | Cut the potatoes into cubes and boil them for 12 minutes. | Die Kartoffeln in Würfel schneiden und 12 Minuten kochen. |  |
| `recipe.beefPotatoes.2` | Cut the beef into strips and fry it in the oil over a high heat for 3 minutes. Take it out. | Das Fleisch in Streifen schneiden und 3 Minuten bei großer Hitze im Öl braten. Herausnehmen. |  |
| `recipe.beefPotatoes.3` | Fry the sliced onion and pepper in the same pan for 6 minutes, add the beef and the salt and serve with the potatoes. | Zwiebel und Paprika in Streifen 6 Minuten in derselben Pfanne braten, Fleisch und Salz dazugeben und mit den Kartoffeln servieren. |  |
| `recipe.salmonBeans` | Baked salmon with potatoes and green beans | Lachs aus dem Ofen mit Kartoffeln und grünen Bohnen |  |
| `recipe.salmonBeans.1` | Bake the salmon at 200 °C (400 °F) for 15 minutes with the lemon juice and half of the salt. | Den Lachs mit Zitronensaft und der Hälfte des Salzes 15 Minuten bei 200 °C im Ofen backen. |  |
| `recipe.salmonBeans.2` | Boil the potatoes for 20 minutes. Add the beans for the last 8 minutes. | Die Kartoffeln 20 Minuten kochen. In den letzten 8 Minuten die Bohnen dazugeben. |  |
| `recipe.salmonBeans.3` | Drain, season with the rest of the salt and serve. | Abgießen, mit dem restlichen Salz würzen und servieren. |  |
| `recipe.tofuRice` | Tofu with vegetables and rice | Tofu mit Gemüse und Reis |  |
| `recipe.tofuRice.1` | Cook the rice as the pack says. | Den Reis nach Packung kochen. |  |
| `recipe.tofuRice.2` | Press the tofu dry, cut it into cubes and fry it in the oil for 8 minutes until it is golden. | Den Tofu trocken drücken, würfeln und 8 Minuten im Öl goldbraun braten. |  |
| `recipe.tofuRice.3` | Add the vegetables in thin strips, fry for 5 minutes and stir in the soy sauce and the sesame. | Das Gemüse in feinen Streifen dazugeben, 5 Minuten braten und Sojasauce und Sesam unterrühren. |  |
| `recipe.chickpeaCurry` | Chickpea curry with spinach | Kichererbsencurry mit Spinat |  |
| `recipe.chickpeaCurry.1` | Cook the rice as the pack says. | Den Reis nach Packung kochen. |  |
| `recipe.chickpeaCurry.2` | Simmer the diced onion, the tomatoes and the coconut milk with curry powder for 8 minutes. | Die gewürfelte Zwiebel mit Tomaten, Kokosmilch und Currypulver 8 Minuten köcheln lassen. |  |
| `recipe.chickpeaCurry.3` | Add the chickpeas, the spinach and the salt and simmer for another 5 minutes. | Kichererbsen, Spinat und Salz dazugeben und weitere 5 Minuten köcheln lassen. |  |
| `recipe.beefPasta` | Pasta with beef and tomato sauce | Nudeln mit Rinderhack und Tomatensauce |  |
| `recipe.beefPasta.1` | Fry the mince in the oil until it is brown and crumbly. Add the finely diced onion and carrot. | Das Hack im Öl krümelig braun braten. Fein gewürfelte Zwiebel und Möhre dazugeben. |  |
| `recipe.beefPasta.2` | Add the tomatoes and the salt and simmer for 15 minutes. Cook the pasta meanwhile. | Tomaten und Salz dazugeben und 15 Minuten köcheln lassen. Währenddessen die Nudeln kochen. |  |
| `recipe.beefPasta.3` | Mix both and sprinkle with the parmesan. | Beides mischen und mit dem Parmesan bestreuen. |  |
| `recipe.turkeyWrap` | Turkey wraps with salad | Wraps mit Pute und Salat |  |
| `recipe.turkeyWrap.1` | Cut the turkey into strips and fry it in the oil for 6 minutes until it is cooked through. Add the salt. | Die Pute in Streifen schneiden und 6 Minuten im Öl braten, bis sie ganz durch ist. Salzen. |  |
| `recipe.turkeyWrap.2` | Warm the tortillas and spread the yoghurt on them. | Die Tortillas erwärmen und mit dem Joghurt bestreichen. |  |
| `recipe.turkeyWrap.3` | Fill them with the turkey, the lettuce and the sliced tomatoes and roll them up. | Mit Pute, Salat und Tomatenscheiben füllen und aufrollen. |  |
| `recipe.eggsTomato` | Eggs in tomato sauce | Eier in Tomatensauce |  |
| `recipe.eggsTomato.1` | Dice the onion and the pepper and fry them in the oil for 5 minutes. | Zwiebel und Paprika würfeln und 5 Minuten im Öl anbraten. |  |
| `recipe.eggsTomato.2` | Add the tomatoes and the salt, season with cumin and simmer for 10 minutes. | Tomaten und Salz dazugeben, mit Kreuzkümmel würzen und 10 Minuten köcheln lassen. |  |
| `recipe.eggsTomato.3` | Crack the eggs into the sauce, cover and let them set for 6 minutes. Eat it with the bread. | Die Eier in die Sauce schlagen und zugedeckt 6 Minuten stocken lassen. Dazu das Brot essen. |  |
| `recipe.couscousFeta` | Couscous salad with feta | Couscoussalat mit Feta |  |
| `recipe.couscousFeta.1` | Pour 120 ml (1/2 cup) of boiling water over the couscous and cover it for 5 minutes. | Den Couscous mit 120 ml kochendem Wasser übergießen und 5 Minuten zudecken. |  |
| `recipe.couscousFeta.2` | Dice the cucumber, the tomatoes and the feta. | Gurke, Tomaten und Feta würfeln. |  |
| `recipe.couscousFeta.3` | Mix everything with the chickpeas and the lemon juice. | Alles mit Kichererbsen und Zitronensaft mischen. |  |
| `recipe.codMash` | Cod with mashed potatoes and peas | Kabeljau mit Kartoffelpüree und Erbsen |  |
| `recipe.codMash.1` | Boil the potatoes for 20 minutes and mash them with the milk, the butter and half of the salt. | Die Kartoffeln 20 Minuten kochen und mit Milch, Butter und der Hälfte des Salzes stampfen. |  |
| `recipe.codMash.2` | Steam the cod over a little water with a lid on for 8 minutes. | Den Kabeljau zugedeckt in wenig Wasser 8 Minuten dünsten. |  |
| `recipe.codMash.3` | Warm the peas for 3 minutes, season with the rest of the salt and serve. | Die Erbsen 3 Minuten erwärmen, mit dem restlichen Salz würzen und servieren. |  |
| `recipe.quinoaBowl` | Quinoa bowl with edamame and avocado | Quinoaschale mit Edamame und Avocado |  |
| `recipe.quinoaBowl.1` | Rinse the quinoa and simmer it in twice as much water for 15 minutes. | Die Quinoa abspülen und in der doppelten Menge Wasser 15 Minuten köcheln lassen. |  |
| `recipe.quinoaBowl.2` | Boil the edamame for 5 minutes and grate the carrots. | Die Edamame 5 Minuten kochen und die Möhren raspeln. |  |
| `recipe.quinoaBowl.3` | Mix everything with the salt and the lemon juice and put slices of avocado on top. | Alles mit Salz und Zitronensaft mischen und Avocadoscheiben darauf legen. |  |
| `recipe.potatoQuark` | Potatoes with herb quark | Kartoffeln mit Kräuterquark |  |
| `recipe.potatoQuark.1` | Boil the potatoes for 20 minutes. | Die Kartoffeln 20 Minuten kochen. |  |
| `recipe.potatoQuark.2` | Stir the quark with the oil, the salt, the sliced spring onions and fresh herbs. | Den Quark mit Öl, Salz, Frühlingszwiebelringen und frischen Kräutern verrühren. |  |
| `recipe.porkCabbage` | Pork with cabbage and carrots | Schweinefilet mit Kohl und Möhren |  |
| `recipe.porkCabbage.1` | Cut the potatoes into cubes and boil them for 12 minutes. | Die Kartoffeln in Würfel schneiden und 12 Minuten kochen. |  |
| `recipe.porkCabbage.2` | Cut the pork into strips, fry it in the oil for 5 minutes until it is cooked through and take it out. | Das Fleisch in Streifen schneiden, 5 Minuten im Öl braten, bis es ganz durch ist, und herausnehmen. |  |
| `recipe.porkCabbage.3` | Fry thin strips of cabbage and carrot for 8 minutes with a little water, add the pork and the salt. | Kohl und Möhren in feinen Streifen mit etwas Wasser 8 Minuten braten, Fleisch und Salz dazugeben. |  |
| `recipe.eggRice` | Fried rice with egg and peas | Gebratener Reis mit Ei und Erbsen |  |
| `recipe.eggRice.1` | Cook the rice as the pack says. Rice from the day before, kept in the fridge, works even better. | Den Reis nach Packung kochen. Reis vom Vortag aus dem Kühlschrank eignet sich noch besser. |  |
| `recipe.eggRice.2` | Fry the diced carrots and the peas in the oil for 4 minutes, add the rice and fry until it is hot. | Möhrenwürfel und Erbsen 4 Minuten im Öl braten, den Reis dazugeben und braten, bis er heiß ist. |  |
| `recipe.eggRice.3` | Push it aside, scramble the eggs in the same pan and mix with the soy sauce. | Alles zur Seite schieben, die Eier in derselben Pfanne stocken lassen und mit der Sojasauce mischen. |  |
| `recipe.soyPasta` | Pasta with soy mince sauce | Nudeln mit Sojahack-Sauce |  |
| `recipe.soyPasta.1` | Soak the soy mince in hot water for 10 minutes and squeeze it out. | Das Sojagranulat 10 Minuten in heißem Wasser einweichen und ausdrücken. |  |
| `recipe.soyPasta.2` | Fry it in the oil with the finely diced onion and carrots for 6 minutes. | Mit fein gewürfelter Zwiebel und Möhre 6 Minuten im Öl anbraten. |  |
| `recipe.soyPasta.3` | Add the tomatoes and the salt and simmer for 10 minutes. Cook the pasta meanwhile. | Tomaten und Salz dazugeben und 10 Minuten köcheln lassen. Währenddessen die Nudeln kochen. |  |
| `recipe.chickenSalad` | Big salad with chicken | Großer Salat mit Hähnchen |  |
| `recipe.chickenSalad.1` | Fry the chicken in half of the oil for 5 minutes on each side until it is cooked through. | Das Hähnchen in der Hälfte des Öls auf jeder Seite 5 Minuten braten, bis es ganz durch ist. |  |
| `recipe.chickenSalad.2` | Cut the vegetables and mix them with the sweetcorn, the rest of the oil, the lemon juice and the salt. | Das Gemüse schneiden und mit Mais, dem restlichen Öl, Zitronensaft und Salz mischen. |  |
| `recipe.chickenSalad.3` | Slice the chicken and put it on top. | Das Hähnchen in Scheiben schneiden und darauf legen. |  |
| `recipe.turkeyCourgette` | Turkey with courgettes and feta | Pute mit Zucchini und Feta |  |
| `recipe.turkeyCourgette.1` | Cut the turkey into strips and fry it in the oil for 6 minutes until it is cooked through. | Die Pute in Streifen schneiden und 6 Minuten im Öl braten, bis sie ganz durch ist. |  |
| `recipe.turkeyCourgette.2` | Add slices of courgette and the diced tomatoes and fry for 6 minutes. | Zucchinischeiben und Tomatenwürfel dazugeben und 6 Minuten braten. |  |
| `recipe.turkeyCourgette.3` | Season with pepper and crumble the feta over it. | Mit Pfeffer würzen und den Feta darüber bröseln. |  |
| `recipe.lentilSalad` | Lentil salad with apple | Linsensalat mit Apfel |  |
| `recipe.lentilSalad.1` | Rinse the lentils and let them drain. | Die Linsen abspülen und abtropfen lassen. |  |
| `recipe.lentilSalad.2` | Dice the apple, grate the carrots and slice the spring onions. | Den Apfel würfeln, die Möhren raspeln und die Frühlingszwiebeln in Ringe schneiden. |  |
| `recipe.lentilSalad.3` | Mix everything with the oil, the lemon juice and the salt. | Alles mit Öl, Zitronensaft und Salz mischen. |  |
| `recipe.prawnNoodles` | Prawns with rice noodles | Garnelen mit Reisnudeln |  |
| `recipe.prawnNoodles.1` | Let the prawns thaw and dab them dry. Soak the noodles as the pack says. | Die Garnelen auftauen lassen und trocken tupfen. Die Nudeln nach Packung einweichen. |  |
| `recipe.prawnNoodles.2` | Fry the sugar snap peas and strips of pepper in the oil for 4 minutes. Add the prawns for 4 minutes. | Zuckerschoten und Paprikastreifen 4 Minuten im Öl braten. Die Garnelen 4 Minuten mitbraten. |  |
| `recipe.prawnNoodles.3` | Mix in the noodles, the lemon juice and the salt. | Nudeln, Zitronensaft und Salz untermischen. |  |
| `recipe.sweetPotatoBeans` | Baked sweet potato with beans | Ofensüßkartoffel mit Bohnen |  |
| `recipe.sweetPotatoBeans.1` | Halve the sweet potato and bake it at 200 °C (400 °F) for 35 to 40 minutes until it is soft. | Die Süßkartoffel halbieren und 35 bis 40 Minuten bei 200 °C im Ofen backen, bis sie weich ist. |  |
| `recipe.sweetPotatoBeans.2` | Warm the beans and the sweetcorn with the salt and mild paprika powder. | Bohnen und Mais mit Salz und mildem Paprikapulver erwärmen. |  |
| `recipe.sweetPotatoBeans.3` | Put both on the sweet potato and finish with the soy yoghurt alternative. | Beides auf die Süßkartoffel geben und die Sojaalternative darauf verteilen. |  |
| `recipe.cauliflowerGratin` | Cauliflower bake with egg and cheese | Blumenkohlauflauf mit Ei und Käse |  |
| `recipe.cauliflowerGratin.1` | Boil the cauliflower in florets for 6 minutes and drain it. | Den Blumenkohl in Röschen 6 Minuten kochen und abgießen. |  |
| `recipe.cauliflowerGratin.2` | Whisk the eggs with the cottage cheese and the salt and pour them over the cauliflower in a dish. | Die Eier mit dem körnigen Frischkäse und dem Salz verquirlen und in einer Form über den Blumenkohl gießen. |  |
| `recipe.cauliflowerGratin.3` | Sprinkle with the grated cheese and bake at 200 °C (400 °F) for 20 minutes. | Mit dem geriebenen Käse bestreuen und 20 Minuten bei 200 °C backen. |  |
| `recipe.skyrStrawberries` | Skyr with strawberries | Skyr mit Erdbeeren |  |
| `recipe.skyrStrawberries.1` | Cut the strawberries and stir them into the skyr. | Die Erdbeeren klein schneiden und unter den Skyr rühren. |  |
| `recipe.cottageTomato` | Cottage cheese with tomatoes | Körniger Frischkäse mit Tomaten |  |
| `recipe.cottageTomato.1` | Dice the tomatoes, mix them with the cottage cheese and season with pepper. | Die Tomaten würfeln, mit dem körnigen Frischkäse mischen und mit Pfeffer würzen. |  |
| `recipe.applePeanut` | Apple with peanut butter | Apfel mit Erdnussmus |  |
| `recipe.applePeanut.1` | Cut the apple into wedges and dip them in the peanut butter. | Den Apfel in Spalten schneiden und in das Erdnussmus tunken. |  |
| `recipe.edamameSnack` | Warm edamame | Warme Edamame |  |
| `recipe.edamameSnack.1` | Boil the edamame for 5 minutes and season with the lemon juice and the salt. | Die Edamame 5 Minuten kochen und mit Zitronensaft und Salz würzen. |  |
| `recipe.soyBanana` | Soy yoghurt alternative with banana and pumpkin seeds | Sojaalternative zu Joghurt mit Banane und Kürbiskernen |  |
| `recipe.soyBanana.1` | Slice the banana, stir it in and sprinkle with the pumpkin seeds. | Die Banane in Scheiben schneiden, unterrühren und mit den Kürbiskernen bestreuen. |  |
| `recipe.hummusRiceCakes` | Rice cakes with hummus and cucumber | Reiswaffeln mit Hummus und Gurke |  |
| `recipe.hummusRiceCakes.1` | Spread the hummus on the rice cakes and put slices of cucumber on top. | Die Reiswaffeln mit Hummus bestreichen und Gurkenscheiben darauf legen. |  |
| `recipe.cocoaQuark` | Cocoa quark with banana | Kakaoquark mit Banane |  |
| `recipe.cocoaQuark.1` | Stir the quark with the milk and the cocoa and add slices of banana. | Den Quark mit Milch und Kakao verrühren und Bananenscheiben dazugeben. |  |
