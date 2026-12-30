import XCTest
@testable import StrandTraining

final class TrainingExchangeImportTests: XCTestCase {
    /// The library the app hands in carries the same title more than once (the bundled catalogue alone
    /// has several); the import must still run and match the row to the first of them.
    func testDuplicateLibraryTitlesDoNotStopTheImport() throws {
        let first = TrainingExercise(id: "catalog:a", title: "Lever Chest Press", mode: .weightReps)
        let second = TrainingExercise(id: "catalog:b", title: "Lever chest press", mode: .weightReps)
        let csv = """
        Date,Workout Name,Exercise Name,Weight,Reps
        2026-09-12 18:00,Push,Lever Chest Press,40,10
        """
        let result = try TrainingCSVImporter.parse(Data(csv.utf8), format: .strong,
                                                   existingExercises: [first, second])
        XCTAssertEqual(result.workouts.first?.exercises.first?.exerciseId, "catalog:a")
        XCTAssertTrue(result.exercises.isEmpty)
    }

    /// The real bundled catalogue goes in as the app passes it.
    func testBundledCatalogueAsLibraryImports() throws {
        let csv = """
        Date,Workout Name,Exercise Name,Weight,Reps
        2026-09-12 18:00,Push,Bench Press,80,8
        """
        XCTAssertNoThrow(try TrainingCSVImporter.parse(Data(csv.utf8), format: .strong,
                                                       existingExercises: BundledExerciseCatalog.exercises))
    }

    private func sets(_ csv: String, pounds: Bool = false) throws -> (sets: [NativeWorkoutSet], result: TrainingHistoryImport) {
        let result = try TrainingCSVImporter.parse(Data(csv.utf8), unlabelledPounds: pounds)
        return (result.workouts.flatMap(\.exercises).flatMap(\.sets), result)
    }

    /// A header or column that says pounds is converted; it used to be dropped or read as kilograms.
    func testPoundsBecomeKilograms() throws {
        let header = try sets("""
        Date,Exercise,Category,Weight (lbs),Reps,Distance,Distance Unit,Time,Comment
        2026-09-12,Bench Press,Chest,225,5,,,,
        """)
        XCTAssertEqual(try XCTUnwrap(header.sets.first?.weightKg), 102.058, accuracy: 0.001)
        XCTAssertFalse(header.result.weightUnitAssumed)
        let column = try sets("""
        Date,Exercise,Category,Weight,Weight Unit,Reps,Distance,Distance Unit,Time,Comment
        2026-09-12,Bench Press,Chest,225,lbs,5,,,,
        2026-09-12,Bench Press,Chest,100,kgs,5,,,,slow
        2026-09-12,Rowing,Cardio,,,,2.5,km,0:10:00,
        """)
        let weights = column.sets.compactMap(\.weightKg)
        XCTAssertEqual(try XCTUnwrap(weights.first { $0 != 100 }), 102.058, accuracy: 0.001)
        XCTAssertTrue(weights.contains(100))
        XCTAssertEqual(column.sets.compactMap(\.distanceM), [2_500])
        XCTAssertFalse(column.result.weightUnitAssumed)
        XCTAssertTrue(column.result.workouts.contains { $0.note == "slow" })
    }

    /// FitNotes on the iPhone has a column for each unit; whichever is filled counts.
    func testBothWeightColumnsAreRead() throws {
        let read = try sets("""
        Date,Exercise,Category,Weight (kg),Weight (lbs),Reps,Distance,Distance Unit,Time,Notes,Kind
        2026-09-12,Bench Press,Chest,100,220.5,5,,,,,
        2026-09-12,Bench Press,Chest,,225,5,,,,,
        """)
        let weights = read.sets.compactMap(\.weightKg)
        XCTAssertEqual(weights.count, 2)
        XCTAssertEqual(weights[0], 100)
        XCTAssertEqual(weights[1], 102.058, accuracy: 0.001)
        XCTAssertFalse(read.result.weightUnitAssumed)
    }

    /// A file that names no unit is read in the wearer's, and says that it was.
    func testAWeightWithoutAUnitIsReadInTheWearersUnit() throws {
        let csv = """
        Date,Workout Name,Exercise Name,Set Order,Weight,Reps,Distance,Seconds
        2026-09-12 18:00:00,Push,Bench Press,1,100,5,0,0
        """
        let kilograms = try sets(csv), pounds = try sets(csv, pounds: true)
        XCTAssertEqual(kilograms.sets.first?.weightKg, 100)
        XCTAssertEqual(try XCTUnwrap(pounds.sets.first?.weightKg), 45.359, accuracy: 0.001)
        XCTAssertTrue(kilograms.result.weightUnitAssumed && pounds.result.weightUnitAssumed)
    }

    /// Strong's newer export: semicolons, decimal commas, rest timers and notes as rows, marked warm-ups.
    func testStrongsNewerExportKeepsOnlyRealSets() throws {
        let read = try sets("""
        Workout #;Date;Workout Name;Duration (sec);Exercise Name;Set Order;Weight (kg);Reps;RPE;Distance (meters);Seconds;Notes;Workout Notes
        1;2026-09-12 18:00:00;Push;3600;Bench Press;W;40;10;;;;;
        1;2026-09-12 18:00:00;Push;3600;Bench Press;1;82,5;5;8,5;;;;
        1;2026-09-12 18:00:00;Push;3600;Bench Press;Rest Timer;;;;;120;;
        1;2026-09-12 18:00:00;Push;3600;Bench Press;Note;;;;;;Pause at the chest;
        1;2026-09-12 18:00:00;Push;3600;Bench Press;D;60;9;;;;;
        """)
        XCTAssertEqual(read.sets.map(\.weightKg), [40, 82.5, 60])
        XCTAssertEqual(read.sets.map(\.phase), [.warmup, .work, .work])
        XCTAssertEqual(read.sets.map(\.intensifier), [.none, .none, .dropSet])
        XCTAssertEqual(read.result.workouts.map(\.title), ["Push"])
        XCTAssertEqual(read.result.skippedRows, 0)
    }
}
