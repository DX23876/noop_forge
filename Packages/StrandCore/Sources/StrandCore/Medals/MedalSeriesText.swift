import Foundation

/// The words of the growing series (`MedalSeries`), as catalogue phrases. The number of a medal is not in them: a screen writes it
/// beside the name, in the wearer's units.
public enum MedalSeriesText {
    public static func title(_ s: MedalSeries) -> CatalogPhrase {
        switch s {
        case .strengthWorkouts: return CatalogPhrase("medal.series.strengthWorkouts.title", "Strength workouts")
        case .workingSets: return CatalogPhrase("medal.series.workingSets.title", "Working sets")
        case .liftedWeight: return CatalogPhrase("medal.series.liftedWeight.title", "Weight lifted")
        case .exercises: return CatalogPhrase("medal.series.exercises.title", "Different exercises")
        case .runs: return CatalogPhrase("medal.series.runs.title", "Runs")
        case .runDistance: return CatalogPhrase("medal.series.runDistance.title", "Running distance")
        case .runs5: return CatalogPhrase("medal.series.runs5.title", "Runs of 5 km")
        case .runs10: return CatalogPhrase("medal.series.runs10.title", "Runs of 10 km")
        case .runsHalf: return CatalogPhrase("medal.series.runsHalf.title", "Half marathons")
        case .runsMarathon: return CatalogPhrase("medal.series.runsMarathon.title", "Marathons")
        case .rideDistance: return CatalogPhrase("medal.series.rideDistance.title", "Cycling distance")
        case .swimDistance: return CatalogPhrase("medal.series.swimDistance.title", "Swimming distance")
        case .hikes: return CatalogPhrase("medal.series.hikes.title", "Hikes")
        case .climb: return CatalogPhrase("medal.series.climb.title", "Metres climbed")
        case .enduranceHours: return CatalogPhrase("medal.series.enduranceHours.title", "Endurance hours")
        case .workouts: return CatalogPhrase("medal.series.workouts.title", "Workouts")
        case .bestStepDay: return CatalogPhrase("medal.series.bestStepDay.title", "Steps in a day")
        case .weekGoals: return CatalogPhrase("medal.series.weekGoals.title", "Weekly goals reached")
        case .activeDays: return CatalogPhrase("medal.series.activeDays.title", "Training days")
        case .steps: return CatalogPhrase("medal.series.steps.title", "Steps in total")
        case .stepDays: return CatalogPhrase("medal.series.stepDays.title", "Days with 8,000 steps")
        case .walkDistance: return CatalogPhrase("medal.series.walkDistance.title", "Walking distance")
        case .sports: return CatalogPhrase("medal.series.sports.title", "Different sports")
        case .mobility: return CatalogPhrase("medal.series.mobility.title", "Mobility sessions")
        case .nights: return CatalogPhrase("medal.series.nights.title", "Nights recorded")
        case .fullNights: return CatalogPhrase("medal.series.fullNights.title", "Full nights")
        case .fullWeeks: return CatalogPhrase("medal.series.fullWeeks.title", "Weeks of good sleep")
        case .chargedDays: return CatalogPhrase("medal.series.chargedDays.title", "Well recovered days")
        case .restTaken: return CatalogPhrase("medal.series.restTaken.title", "Rest at the right time")
        case .comebacks: return CatalogPhrase("medal.series.comebacks.title", "Back again")
        case .foodDays: return CatalogPhrase("medal.series.foodDays.title", "Days with food logged")
        case .fullFoodDays: return CatalogPhrase("medal.series.fullFoodDays.title", "Complete food days")
        case .differentFoods: return CatalogPhrase("medal.series.differentFoods.title", "Different foods")
        case .plannedMeals: return CatalogPhrase("medal.series.plannedMeals.title", "Planned meals")
        case .goals: return CatalogPhrase("medal.series.goals.title", "Goals reached")
        case .balancedWeeks: return CatalogPhrase("medal.series.balancedWeeks.title", "Balanced weeks")
        case .allRoundWeeks: return CatalogPhrase("medal.series.allRoundWeeks.title", "All-round weeks")
        case .bestLifts: return CatalogPhrase("medal.series.bestLifts.title", "Personal bests")
        case .strengthWeeks: return CatalogPhrase("medal.series.strengthWeeks.title", "Weeks with strength")
        case .longSessions: return CatalogPhrase("medal.series.longSessions.title", "Long sessions")
        case .activeWeeks: return CatalogPhrase("medal.series.activeWeeks.title", "Active weeks")
        case .fullMonths: return CatalogPhrase("medal.series.fullMonths.title", "Months of good sleep")
        case .restWeeks: return CatalogPhrase("medal.series.restWeeks.title", "Weeks with rest")
        case .foodWeeks: return CatalogPhrase("medal.series.foodWeeks.title", "Weeks with food logged")
        case .variedWeeks: return CatalogPhrase("medal.series.variedWeeks.title", "Varied weeks")
        case .trainingYears: return CatalogPhrase("medal.series.trainingYears.title", "Years of training")
        case .midsummer: return CatalogPhrase("medal.series.midsummer.title", "Midsummer")
        case .leapDay: return CatalogPhrase("medal.series.leapDay.title", "Leap day")
        case .newYear: return CatalogPhrase("medal.series.newYear.title", "Into the new year")
        }
    }

    /// What counts, one sentence.
    public static func line(_ s: MedalSeries) -> CatalogPhrase {
        switch s {
        case .strengthWorkouts: return CatalogPhrase("medal.series.strengthWorkouts.line", "Every strength workout counts.")
        case .workingSets: return CatalogPhrase("medal.series.workingSets.line", "Every working set you log. Warm-ups stay out.")
        case .liftedWeight: return CatalogPhrase("medal.series.liftedWeight.line", "Weight times repetitions, added up over all working sets.")
        case .exercises: return CatalogPhrase("medal.series.exercises.line", "How many exercises you have trained so far.")
        case .runs: return CatalogPhrase("medal.series.runs.line", "Every run of ten minutes or more.")
        case .runDistance: return CatalogPhrase("medal.series.runDistance.line", "All your runs added up.")
        case .runs5: return CatalogPhrase("medal.series.runs5.line", "Every run of at least 5 km.")
        case .runs10: return CatalogPhrase("medal.series.runs10.line", "Every run of at least 10 km.")
        case .runsHalf: return CatalogPhrase("medal.series.runsHalf.line", "Every run over the half marathon distance.")
        case .runsMarathon: return CatalogPhrase("medal.series.runsMarathon.line", "Every run over the marathon distance.")
        case .rideDistance: return CatalogPhrase("medal.series.rideDistance.line", "All your rides added up.")
        case .swimDistance: return CatalogPhrase("medal.series.swimDistance.line", "All your swims added up.")
        case .hikes: return CatalogPhrase("medal.series.hikes.line", "Every hike you record.")
        case .climb: return CatalogPhrase("medal.series.climb.line", "Every climb in your workouts, added up.")
        case .enduranceHours: return CatalogPhrase("medal.series.enduranceHours.line", "Time spent in endurance training.")
        case .workouts: return CatalogPhrase("medal.series.workouts.line", "Every workout of ten minutes or more.")
        case .bestStepDay: return CatalogPhrase("medal.series.bestStepDay.line", "Your best day so far.")
        case .weekGoals: return CatalogPhrase("medal.series.weekGoals.line", "Every weekly goal you reached.")
        case .activeDays: return CatalogPhrase("medal.series.activeDays.line", "Days with training, in total. Rest days cost nothing.")
        case .steps: return CatalogPhrase("medal.series.steps.line", "Every step the app has counted.")
        case .stepDays: return CatalogPhrase("medal.series.stepDays.line", "Days with at least 8,000 steps, in total.")
        case .walkDistance: return CatalogPhrase("medal.series.walkDistance.line", "All your recorded walks added up.")
        case .sports: return CatalogPhrase("medal.series.sports.line", "How many sports you have done so far.")
        case .mobility: return CatalogPhrase("medal.series.mobility.line", "Stretching, yoga and mobility of ten minutes or more.")
        case .nights: return CatalogPhrase("medal.series.nights.line", "Every night with recorded sleep.")
        case .fullNights: return CatalogPhrase("medal.series.fullNights.line", "Nights with at least seven hours of sleep.")
        case .fullWeeks: return CatalogPhrase("medal.series.fullWeeks.line", "Weeks with at least five full nights.")
        case .chargedDays: return CatalogPhrase("medal.series.chargedDays.line", "Days with a Charge of 70 or more.")
        case .restTaken: return CatalogPhrase("medal.series.restTaken.line", "Days with a low Charge on which you did not train.")
        case .comebacks: return CatalogPhrase("medal.series.comebacks.line", "The first training after more than two weeks off.")
        case .foodDays: return CatalogPhrase("medal.series.foodDays.line", "Every day with something in your food diary.")
        case .fullFoodDays: return CatalogPhrase("medal.series.fullFoodDays.line", "Days you marked as completely logged.")
        case .differentFoods: return CatalogPhrase("medal.series.differentFoods.line", "How many different foods you have eaten so far.")
        case .plannedMeals: return CatalogPhrase("medal.series.plannedMeals.line", "Meals from your meal plan that you ate.")
        case .goals: return CatalogPhrase("medal.series.goals.line", "Every long-term goal you reached.")
        case .balancedWeeks: return CatalogPhrase("medal.series.balancedWeeks.line", "Weeks with three to five training days and five full nights.")
        case .allRoundWeeks: return CatalogPhrase("medal.series.allRoundWeeks.line", "Weeks with strength, endurance and mobility.")
        case .bestLifts: return CatalogPhrase("medal.series.bestLifts.line", "A heavier set than ever before in one exercise. The first time sets the mark.")
        case .strengthWeeks: return CatalogPhrase("medal.series.strengthWeeks.line", "Weeks with at least two days of strength training.")
        case .longSessions: return CatalogPhrase("medal.series.longSessions.line", "Endurance training of an hour or more.")
        case .activeWeeks: return CatalogPhrase("medal.series.activeWeeks.line", "Weeks with at least two training days.")
        case .fullMonths: return CatalogPhrase("medal.series.fullMonths.line", "Months with at least twenty full nights.")
        case .restWeeks: return CatalogPhrase("medal.series.restWeeks.line", "Weeks with training and at least two rest days.")
        case .foodWeeks: return CatalogPhrase("medal.series.foodWeeks.line", "Weeks with at least five days in your food diary.")
        case .variedWeeks: return CatalogPhrase("medal.series.variedWeeks.line", "Weeks with at least twenty different foods.")
        case .trainingYears: return CatalogPhrase("medal.series.trainingYears.line", "Years with at least a hundred training days.")
        case .midsummer: return CatalogPhrase("medal.series.midsummer.line", "Training on the twenty-first of June.")
        case .leapDay: return CatalogPhrase("medal.series.leapDay.line", "Training on the twenty-ninth of February.")
        case .newYear: return CatalogPhrase("medal.series.newYear.line", "Training on the first of January.")
        }
    }

    public static func rarity(_ r: MedalSeries.Rarity) -> CatalogPhrase {
        switch r {
        case .common: return CatalogPhrase("medal.rarity.common", "Common medal")
        case .uncommon: return CatalogPhrase("medal.rarity.uncommon", "Uncommon medal")
        case .rare: return CatalogPhrase("medal.rarity.rare", "Rare medal")
        case .epic: return CatalogPhrase("medal.rarity.epic", "Epic medal")
        case .legendary: return CatalogPhrase("medal.rarity.legendary", "Legendary medal")
        }
    }

    public static func area(_ a: MedalSeries.Area) -> CatalogPhrase {
        switch a {
        case .strength: return CatalogPhrase("medal.area.strength", "Strength")
        case .endurance: return CatalogPhrase("medal.area.endurance", "Endurance")
        case .everyday: return CatalogPhrase("medal.area.everyday", "Everyday")
        case .sleep: return CatalogPhrase("medal.area.sleep", "Sleep")
        case .recovery: return CatalogPhrase("medal.area.recovery", "Recovery")
        case .nutrition: return CatalogPhrase("medal.area.nutrition", "Nutrition")
        case .goals: return CatalogPhrase("medal.area.goals", "Goals")
        case .special: return CatalogPhrase("medal.area.special", "Special")
        }
    }
}
// i18n: data
