import SwiftUI

// Generated from the shared mockup figure set (mockups/sub-library/fig07.js and icons.js,
// shared rules §2 and §8): one figure per lift, so a lift has the same figure on every surface.
// Plain paths on a 24 grid: limbs 3.4, gear 2.2, round caps and joins; a 2.9 disc head.
// Ops: h head (x y) · l limb polyline · g gear polyline · p rounded plate (cx cy w h) · c disc (cx cy r).

// The tables are one string each, read once at run time: large dictionary literals slow
// optimised builds.
nonisolated enum LiftFigures {
    /// Each figure as its drawing ops, one op per ";".
    static let source: [String: String] = table(sourceText)

    /// The lift → figure map. Lifts not listed take a figure from their name (`key(for:)`).
    static let byName: [String: String] = table(namesText)

    /// "key|value" lines.
    static func table(_ text: String) -> [String: String] {
        var out: [String: String] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "|", maxSplits: 1)
            if parts.count == 2 { out[String(parts[0])] = String(parts[1]) }
        }
        return out
    }

    private static let sourceText = """
@arms|h 11.6 4.2;l 8.8 9.2 14.4 9.2;l 11.6 9.2 11.6 14.8;l 8.8 9.2 5.8 14.4;p 5.3 15.8 5.4 2.8;l 14.4 9.2 18 12.4 18.4 7.2;p 18.5 5.6 5.4 2.8;l 10.6 14.8 10 21.6;l 12.6 14.8 13.2 21.6
@bench|g 3.4 21.1 17.4 21.1;g 5.4 21.1 5.4 23;g 15.6 21.1 15.6 23;h 4.4 14.4;l 8.6 17.4 15.6 17.4 19.4 14.2 20.2 21.6;l 11.6 16.8 11.6 9.4;g 6.2 7.2 17 7.2;c 4.4 7.2 3.3;c 18.8 7.2 3.3
@core|g 2.6 21.1 21.4 21.1;h 5.4 9.6;l 8 12.8 11.8 19.2 16.2 13.4 20 19.2
@deadlift|h 12 4.2;l 12 7.8 12 13.8;l 8.4 14.6 9 8.8 15 8.8 15.6 14.6;l 11 13.8 10.2 21.6;l 13 13.8 13.8 21.6;g 4.4 15.2 19.6 15.2;p 3.3 15.2 3 7.2;p 20.7 15.2 3 7.2
@full|h 12 4.8;l 4.6 3.8 9.2 9.2 14.8 9.2 19.4 3.8;l 12 9.2 12 14.4;l 12 14.4 7.4 21.6;l 12 14.4 16.6 21.6
@generic|h 12 4.4;l 5 9.4 19 9.4;l 12 9.4 12 14.8;l 11 14.6 10.2 21.6;l 13 14.6 13.8 21.6;p 3.5 9.4 3 6.4;p 20.5 9.4 3 6.4
@legs|h 14 4.4;l 11.6 8.6 7.2 14 14.4 14.9 12.8 21 16.6 21;l 12 9.8 20 9.8
@lower|h 11.4 3.9;l 11.4 7.6 11.4 13.4 16.4 13.8 16.6 21.2;l 11.4 13.4 9 19.6 4.4 20.6;l 11.8 8.8 13.4 12.4
@press|g 4.6 3.6 19.4 3.6;p 3.3 3.6 3 5.6;p 20.7 3.6 3 5.6;l 7.4 4.2 8.8 11.2 15.2 11.2 16.6 4.2;h 12 8.2;l 12 11.2 12 15.8 7.4 21.6;l 12 15.8 16.6 21.6
@pull|g 2.2 2.8 21.8 2.8;l 5.2 3.6 5.6 8.6 9.6 11 14.4 11 18.4 8.6 18.8 3.6;h 12 7.6;l 12 11.2 12 16;l 11.2 16 11 21.6;l 12.8 16 13 21.6
@push|g 2.6 21.1 21.4 21.1;h 4.3 7.7;l 8.8 10.4 20.8 18.2;l 8.8 10.8 8.8 18.2
@squat|g 4.4 8.8 19.6 8.8;p 3.2 8.8 2.8 6.4;p 20.8 8.8 2.8 6.4;h 12 4.9;l 12 9 12 14.4;l 9.6 14.4 14.4 14.4;l 9.6 14.4 5.6 16.8 7 21.6;l 14.4 14.4 18.4 16.8 17 21.6
@upper|h 12 5;l 7.8 10.2 4.6 10.6 5.2 5.2;l 16.2 10.2 19.4 10.6 18.8 5.2;g 8 9 16 9 14.6 15.6 9.4 15.6;l 10.4 15.6 9.6 21.6;l 13.6 15.6 14.4 21.6
arnold|g 6.8 17.4 17.2 17.4;h 12 6.4;l 12 10.6 12 16.4;l 10.4 17.4 9.8 21.6;l 13.6 17.4 14.2 21.6;l 14.2 11 17.8 8.4 17.8 4.4;p 17.8 3.2 5.6 2.8;l 9.8 11 6.8 13.8 7.2 9.4;p 7.2 8 5.6 2.8
bbcurl|h 12 4.6;l 12 8.8 12 15;l 11 15 10.2 21.6;l 13 15 13.8 21.6;l 9.6 9.4 8.8 14.4 6.8 11.2;l 14.4 9.4 15.2 14.4 17.2 11.2;g 4.4 11.2 19.6 11.2;p 3.2 11.2 2.4 6;p 20.8 11.2 2.4 6
cablefly|g 2.4 2.4 5.2 13.6;g 21.6 2.4 18.8 13.6;h 12 4.8;l 5.2 13.6 9 9.4 15 9.4 18.8 13.6;l 12 9.4 12 15;l 11 15 9.8 21.6;l 13 15 14.2 21.6
closegrip|g 3.4 21.1 17.4 21.1;g 5.4 21.1 5.4 23;g 15.6 21.1 15.6 23;h 4.4 14.4;l 8.6 17.4 15.6 17.4 19.4 14.2 20.2 21.6;l 11.6 16.8 11.6 9.8;g 8.8 8.4 14.4 8.4;p 7.6 8.4 2.4 6;p 15.6 8.4 2.4 6
dbbench|g 3.4 21.1 17.4 21.1;g 5.4 21.1 5.4 23;g 15.6 21.1 15.6 23;h 4.4 14.4;l 8.6 17.4 13.4 17.4 17 12.4 20.4 17.8;l 11 16.8 11 10.4;p 11 8.6 6.2 3
dbfloor|g 2.4 21.4 21.6 21.4;h 4.2 17.4;l 7.8 18.8 13.4 18.8 17.4 13.6 20.6 19.6;l 9.8 18.4 9.8 11.4;p 9.8 9.6 6.2 3
dbfly|g 3.4 21.1 17.4 21.1;g 5.4 21.1 5.4 23;g 15.6 21.1 15.6 23;h 4.4 14.4;l 8.6 17.4 15.6 17.4 19.4 14.2 20.2 21.6;l 7.2 10.2 11.6 16.6 16 10.2;p 6.4 8.8 4.8 2.8;p 16.8 8.8 4.8 2.8
decline|g 3.4 20.4 16.6 16.4;g 5.4 19.8 5.4 23;g 14.8 17 14.8 23;h 4.6 15.4;l 8.6 16.6 15.2 14.4 18.4 10.4 21 14.2;l 11.2 15.8 11.2 8.6;g 5.8 7.4 16.6 7.4;c 4.2 7.4 2.8;c 18.2 7.4 2.8
facepull|g 15.8 7.2 22 7.2;h 8.6 5.4;l 9 9.4 9.6 15.2;l 9.6 15.2 7.8 21.6;l 9.6 15.2 12.2 21.6;l 9.4 10.4 12.6 7.2 15.4 8.6;p 15.8 7.2 2.6 4
goblet|h 9.6 6.8;l 10 10.8 12 16.6 17.2 15.6 15.2 21.6;l 10.6 11.8 14.2 12.4;p 15.6 11.6 3 5.6
hammer|h 11.4 4.6;l 11.4 8.8 11.4 15;l 11 15 10.2 21.6;l 11.8 15 13 21.6;l 11.6 9.6 11.6 14.2 15.4 11.6;p 16.4 10.8 3 5.8
incbb|g 5.6 12.4 11.2 19.4 16.8 19.4;g 11.2 19.4 11.2 22.4;h 6.2 7.8;l 8.8 11 13.2 16.8 18 15.6 18.6 21.6;l 9.6 11.6 9.6 5;g 4.8 4.4 14.4 4.4;c 3.4 4.4 2.6;c 15.8 4.4 2.6
incdb|g 5.6 12.4 11.2 19.4 16.8 19.4;g 11.2 19.4 11.2 22.4;h 6.2 7.8;l 8.8 11 13.2 16.8 18 15.6 18.6 21.6;l 9.8 11.8 13.6 7.6;p 15 6.2 6 3
incfly|g 5.6 12.4 11.2 19.4 16.8 19.4;g 11.2 19.4 11.2 22.4;h 6.2 7.8;l 8.8 11 13.2 16.8 18 15.6 18.6 21.6;l 18.6 9.4 10 11.8 3.4 15.6;p 19.8 8.6 2.8 4.8;p 2.6 16.8 4.8 2.8
landmine|g 2.2 21.4 17.6 7.2;h 15.6 3.8;l 15.2 8 13.8 14.2;l 13.8 14.2 10.4 21.6;l 13.8 14.2 18 21.6;l 15 8.6 18.2 7.8
legpress|g 2.8 9.8 8.6 19.4 13.4 19.4;g 8.6 19.4 8.6 22.2;h 4 7.2;l 5.8 11 9.6 17.4 15 11.4 19.2 14.2;g 21.2 8.2 18.6 19.4
machchest|g 6.6 3.6 6.6 16.6 14.4 16.6;g 11 16.6 11 21.8;h 9.8 5.2;l 9.8 9.4 9.8 15.2 15.8 15.2 16.4 21.6;l 10.2 10.2 18.2 10.2;g 20 6.6 20 13.8
machshoulder|g 6.6 3.6 6.6 16.6 14.4 16.6;g 11 16.6 11 21.8;h 9.8 5.6;l 9.8 9.8 9.8 15.2 15.8 15.2 16.4 21.6;l 10.4 10.4 14.4 8.6 14.4 3.2;g 12 2.2 18.4 2.2
ohtri|h 10.6 6.8;l 10.8 11 10.8 15.6;l 10.4 15.6 9.6 21.6;l 11.2 15.6 12.4 21.6;l 11.2 10.6 13 3.4 8.6 5.4;p 7.2 6 3 5.6
onearm|h 12 6.2;l 12 10.4 12 15.4;l 11 15.4 10.2 21.6;l 13 15.4 13.8 21.6;l 13.8 10.6 17 8.2 17 4.2;p 17 2.8 5.6 2.8;l 10.2 10.6 7.6 13.2 10.4 15
pecdeck|g 7 16.8 17 16.8;h 12 4.6;l 5.6 3.4 5.6 9.6 18.4 9.6 18.4 3.4;l 12 9.6 12 15.6;l 10.4 16.8 10 21.6;l 13.6 16.8 14 21.6;p 3.4 6.6 2.2 7.6;p 20.6 6.6 2.2 7.6
pulldown|g 8.6 2.4 17.6 2.4;g 13 2.4 13 0.6;g 7.4 17.4 13.6 17.4;g 10.4 17.4 10.4 21.8;h 9.4 6.2;l 9.8 10.2 10.6 16.2 16.4 16.2 16.8 21.6;l 10.2 10.8 13.6 7.8 13.2 3.4;p 16.6 14 4.2 2.4
pullover|g 6.4 21.1 20.4 21.1;g 8.4 21.1 8.4 23;g 18.6 21.1 18.6 23;h 8.6 14.2;l 12.4 17.4 19 17.4 21.4 21.4;l 11.8 16.6 6.6 9.4 3.2 8;p 2.8 6.2 3.2 5.4
pushdown|g 17.4 2.2 16.6 13.2;h 11.4 4.6;l 11.4 8.8 11.4 15;l 11 15 10.2 21.6;l 11.8 15 13 21.6;l 11.8 9.6 12.4 13.8 16.6 15;p 16.8 16.2 3 3
pushpress|h 12 3.8;g 4.4 8.8 19.6 8.8;p 3.2 8.8 2.6 6;p 20.8 8.8 2.6 6;l 7.6 8.8 8.6 11.6 15.4 11.6 16.4 8.8;l 12 11.6 12 14.8;l 12 14.8 7.8 17.6 9.4 21.6;l 12 14.8 16.2 17.6 14.6 21.6
row|h 4.2 8.2;l 6.8 9.4 14.4 11.4;l 14.4 11.4 16.4 16.2 15.4 21.6;l 14.4 11.4 12.8 21.6;l 8.2 10.2 8.4 13.6;c 8.4 16.4 3
seateddb|g 6.8 17.4 17.2 17.4;h 12 6.8;l 5.4 4.6 5.4 10.2 18.6 10.2 18.6 4.6;l 12 10.4 12 16.4;l 10.4 17.4 9.8 21.6;l 13.6 17.4 14.2 21.6;p 5.4 3 5.6 2.8;p 18.6 3 5.6 2.8
skull|g 3.4 21.1 17.4 21.1;g 5.4 21.1 5.4 23;g 15.6 21.1 15.6 23;h 4.4 14.4;l 8.6 17.4 15.6 17.4 19.4 14.2 20.2 21.6;l 11.2 16.6 10.4 9.2 5.4 9.6;p 4 8.6 3 5.2
squeeze|g 3.4 21.1 17.4 21.1;g 5.4 21.1 5.4 23;g 15.6 21.1 15.6 23;h 4.4 14.4;l 8.6 17.4 21.4 17.4;l 10.2 16.8 14.6 11.6;p 15.8 9.6 5 5
"""

    private static let namesText = """
Arnold Press|arnold
Assisted Dip|@upper
Assisted Pull-Up|@pull
Back Squat|@squat
Band Curl|@arms
Band Lateral Raise|@generic
Band Overhead Press|@press
Band Pull-Apart|facepull
Band Pulldown|pulldown
Band Row|row
Barbell Curl|bbcurl
Barbell Row|row
Bench Press|@bench
Bent-Over DB Row|row
Bodyweight Squat|@legs
Bulgarian Split Squat|@legs
Cable Crunch|@core
Cable Curl|@arms
Cable Fly|cablefly
Cable Glute Kickback|@lower
Cable Lateral Raise|@generic
Calf Raise|@lower
Chest-Supported DB Row|row
Chin-Up|@pull
Close-Grip Bench|closegrip
Close-Grip Bench Press|closegrip
Close-Grip Push-Up|@push
Concentration Curl|hammer
Couch Hip Thrust|@lower
DB Bench Press|dbbench
DB Calf Raise|@lower
DB Clean and Press|pushpress
DB Curl|@arms
DB Floor Press|dbfloor
DB Fly|dbfly
DB Hip Thrust|@lower
DB Kickback|pushdown
DB Pullover|pullover
DB Reverse Lunge|@legs
DB Romanian Deadlift|@lower
DB Seal Row|row
DB Shrug|@deadlift
DB Skull Crusher|skull
DB Snatch|onearm
DB Squeeze Press|squeeze
DB Step-Up|@legs
DB Sumo Squat|goblet
DB Thruster|pushpress
DB Upright Row|@arms
DB Walking Lunge|@legs
DB Wrist Curl|@arms
DB Y Raise|@full
Deadlift|@deadlift
Decline Bench Press|decline
Decline Push-Up|@push
Dip|@upper
EZ-Bar Curl|bbcurl
EZ-Bar Skull Crusher|skull
Face Pull|facepull
Farmer's Carry|@generic
Front Raise|@upper
Front Squat|@squat
Glute Bridge|@lower
Goblet Squat|goblet
Hack Squat|legpress
Hammer Curl|hammer
Hanging Leg Raise|@core
Hip Thrust|@lower
Incline Bench Press|incbb
Incline DB Curl|@arms
Incline DB Fly|incfly
Incline DB Press|incdb
Incline Push-Up|@push
Inverted Row|row
KB Clean|@full
KB Goblet Squat|goblet
KB Overhead Press|onearm
KB Rack Carry|@generic
KB Row|row
Kettlebell Swing|@lower
Kroc Row|row
Landmine Press|landmine
Lat Pulldown|pulldown
Lateral Raise|@generic
Leaning Lateral Raise|@generic
Leg Extension|legpress
Leg Press|legpress
Machine Calf Raise|@lower
Machine Chest Press|machchest
Machine Row|row
Machine Shoulder Press|machshoulder
Negative Pull-Up|@pull
Overhead Cable Extension|ohtri
Overhead DB Extension|ohtri
Overhead Press|@press
Overhead Triceps Press|ohtri
Pec Deck|pecdeck
Pike Push-Up|@push
Pistol Squat|@legs
Plank|@core
Pull-Up|@pull
Push Press|pushpress
Push-Up|@push
Rear Delt Fly|@full
Renegade Row|@push
Reverse Lunge|@legs
Romanian Deadlift|@lower
Seated Cable Row|row
Seated DB Press|seateddb
Seated Leg Curl|legpress
Seated OHP|machshoulder
Single-Arm Cable Row|row
Single-Arm DB Press|onearm
Single-Arm DB Row|row
Single-Leg DB Calf Raise|@lower
Single-Leg DB RDL|@lower
Single-Leg Glute Bridge|@lower
Smith Machine Squat|@squat
Spider Curl|@arms
Split Squat|@legs
Standing DB Press|@upper
Standing OHP|@press
Suitcase Carry|@generic
Tate Press|skull
Trap Bar Deadlift|@deadlift
Tricep Pushdown|pushdown
Triceps Pushdown|pushdown
Turkish Get-Up|@core
Weighted Dip|@upper
Weighted Pull-Up|@pull
Weighted Push-Up|@push
Zottman Curl|hammer
"""
}
