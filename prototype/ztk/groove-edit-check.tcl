# groove-edit-check.tcl -- tests for the Groove editing model in groove.tcl.
#
# The editing procs mirror Groove.swift's `// MARK: Editing` methods. They are
# pure: each takes a config and returns a new one, so these tests need no sound
# card and no audio capability.
#
#   ztcl --allow audio,event,file,channels prototype/ztk/groove-edit-check.tcl
#
# Exit status is 0 when every test passes.

source [file join [file dirname [info script]] groove.tcl]

namespace eval check {
    variable pass 0
    variable fail 0
}

proc check::ok {cond msg} {
    if {$cond} {
        incr ::check::pass
        puts "ok   $msg"
    } else {
        incr ::check::fail
        puts "FAIL $msg"
    }
}

proc check::eq {got want msg} {
    check::ok [expr {$got eq $want}] "$msg \[got {$got}, want {$want}\]"
}

proc check::near {got want tol msg} {
    check::ok [expr {abs($got - $want) <= $tol}] \
        "$msg \[got $got, want $want\]"
}

proc check::near-list {got want tol msg} {
    set same [expr {[llength $got] == [llength $want]}]
    if {$same} {
        foreach a $got b $want {
            if {abs($a - $b) > $tol} { set same 0; break }
        }
    }
    check::ok $same "$msg \[got {$got}, want {$want}\]"
}

proc check::fails {script pattern msg} {
    set code [catch {uplevel 1 $script} err]
    set hit [expr {$code && [string match $pattern $err]}]
    check::ok $hit "$msg \[$err\]"
}

# ---------------------------------------------------------------- helpers

# Six pads with placeholder sounds: the editing tests never load or play one.
proc pads {} {
    set out {}
    for {set i 0} {$i < 6} {incr i} { lappend out [list sound$i 1.0 0] }
    return $out
}

proc cfg {args} {
    return [groove::config -pads [pads] {*}$args]
}

# A grid of PADS rows, STEPS columns, all empty.
proc empty {steps} {
    return [lrepeat 6 [lrepeat $steps .]]
}

# with ROWS PAD STEP V ... -- ROWS with cells set, as alternating triples.
proc with {rows args} {
    foreach {pad step v} $args { lset rows $pad $step $v }
    return $rows
}

# ---------------------------------------------------------------- the cycle

proc test-cycle {} {
    puts "\n-- the velocity cycle"

    check::eq [groove::after .] hard "empty steps to hard"
    check::eq [groove::after hard] medium "hard steps to medium"
    check::eq [groove::after medium] soft "medium steps to soft"
    check::eq [groove::after soft] . "soft steps back to empty"
    check::eq [groove::after H] medium "a shorthand token cycles too"

    set c [cfg -hits [empty 8]]
    set c [groove::cycle $c 0 0]
    check::eq [groove::hit $c 0 0] hard "the first tap is a hard hit"
    set c [groove::cycle $c 0 0]
    check::eq [groove::hit $c 0 0] medium "the second tap is medium"
    set c [groove::cycle $c 0 0]
    check::eq [groove::hit $c 0 0] soft "the third tap is soft"
    set c [groove::cycle $c 0 0]
    check::eq [groove::hit $c 0 0] . "the fourth tap clears it"

    set c [cfg -hits [empty 8]]
    set d [groove::cycle $c 0 0]
    check::eq [groove::hit $c 0 0] . "cycle returns a new config"
    check::eq [groove::hit $d 0 0] hard "leaving the original alone"

    set c [groove::setHit $c 1 3 medium]
    check::eq [groove::hit $c 1 3] medium "setHit writes a velocity"
    check::eq [groove::hit $c 1 4] . "setHit leaves the neighbours"
    set c [groove::setHit $c 1 3 .]
    check::eq [groove::hit $c 1 3] . "setHit clears with a dot"

    set same [groove::setHit $c 9 0 hard]
    check::ok [expr {$same eq $c}] "a pad outside the grid leaves the config"
    set same [groove::setHit $c 0 99 hard]
    check::ok [expr {$same eq $c}] "a step outside the grid leaves the config"

    check::fails {groove::setHit $c 0 0 loud} {*bad hit*} \
        "an unknown velocity is refused"
    check::fails {groove::after loud} {*bad hit*} \
        "after refuses an unknown hit"
}

proc test-clear {} {
    puts "\n-- clearing a row"

    set c [cfg -hits [with [empty 8] 0 0 h 0 4 h 2 0 m 3 7 s]]
    set c [groove::clearRow $c 0]
    check::eq [groove::hit $c 0 0] . "clearRow empties the pad's first step"
    check::eq [groove::hit $c 0 4] . "clearRow empties the whole pad"
    check::eq [groove::hit $c 2 0] medium "clearRow leaves the other pads"
    check::eq [groove::hit $c 3 7] soft "clearRow leaves the last pad"
    check::ok [expr {[groove::clearRow $c 9] eq $c}] \
        "a pad outside the grid leaves the config"
}

# ---------------------------------------------------------------- labels

proc test-labels {} {
    puts "\n-- resolution labels"

    check::eq [groove::resolutionLabel 2 {4 4}] 8ths "2 steps in /4 is 8ths"
    check::eq [groove::resolutionLabel 4 {4 4}] 16ths "4 steps in /4 is 16ths"
    check::eq [groove::resolutionLabel 3 {4 4}] Triplets "3 steps is triplets"
    check::eq [groove::resolutionLabel 2 {2 2}] Quarters "2 steps in /2 is quarters"
    check::eq [groove::resolutionLabel 1 {6 8}] 8ths "1 step in /8 is 8ths"
    check::eq [groove::resolutionLabel 2 {6 8}] 16ths "2 steps in /8 is 16ths"
    check::eq [groove::resolutionLabel 1 {5 16}] 16ths "1 step in /16 is 16ths"
}

# ---------------------------------------------------------------- bars

proc test-bars {} {
    puts "\n-- bars"

    set c [cfg -hits [with [empty 8] 0 0 h 0 4 h 1 2 m]]
    check::eq [groove::stepCount $c] 8 "one bar of 8ths has eight steps"

    set two [groove::setBars $c 2]
    check::eq [dict get $two -bars] 2 "setBars sets two bars"
    check::eq [groove::stepCount $two] 16 "two bars have twice the steps"
    check::eq [groove::hit $two 0 0] hard "bar 1 keeps its kick"
    check::eq [groove::hit $two 0 4] hard "bar 1 keeps its second kick"
    check::eq [groove::hit $two 0 8] hard "bar 2 repeats the kick"
    check::eq [groove::hit $two 1 10] medium "bar 2 repeats the snare"

    set one [groove::setBars $two 1]
    check::eq [dict get $one -bars] 1 "setBars goes back to one bar"
    check::eq [groove::stepCount $one] 8 "one bar again"
    check::eq [groove::hit $one 0 0] hard "going back keeps bar 1"

    check::ok [expr {[groove::setBars $c 3] eq $c}] "three bars are refused"
    check::ok [expr {[groove::setBars $c 1] eq $c}] "the same bars is a no-op"
}

# ---------------------------------------------------------------- resolution

proc test-resolution {} {
    puts "\n-- resolution changes"

    set c [cfg -hits [with [empty 8] 0 0 h 0 4 h 2 1 m 2 3 m]]
    set s16 [groove::setResolution $c 4]
    check::eq [dict get $s16 -resolution] 4 "setResolution sets 16ths"
    check::eq [groove::stepCount $s16] 16 "16ths have sixteen steps"
    check::eq [groove::hit $s16 0 0] hard "the downbeat stays on step 0"
    check::eq [groove::hit $s16 0 8] hard "the second kick doubles to step 8"
    check::eq [groove::hit $s16 2 2] medium "the off-beat 8th moves to step 2"
    check::eq [groove::hit $s16 2 6] medium "and the next to step 6"

    # 16ths -> 8ths is lossy: steps 1 and 2 both round to step 1, so the harder
    # hit is the one that stays.
    set dense [cfg -resolution 4 -hits [with [empty 16] 0 1 m 0 2 h]]
    set s8 [groove::setResolution $dense 2]
    check::eq [groove::hit $s8 0 1] hard "two hits on one 8th keep the harder"

    # 8ths -> triplets: each hit lands on the nearest triplet.
    set t [groove::setResolution $c 3]
    check::eq [dict get $t -resolution] 3 "setResolution sets triplets"
    check::eq [groove::stepCount $t] 12 "triplets have twelve steps"
    check::eq [groove::hit $t 0 0] hard "the downbeat stays"
    check::eq [groove::hit $t 0 6] hard "the second kick is triplet 6"
    check::eq [groove::hit $t 2 2] medium "the first off-beat rounds to triplet 2"
    check::eq [groove::hit $t 2 5] medium "the second off-beat rounds to triplet 5"

    check::ok [expr {[groove::setResolution $c 5] eq $c}] \
        "an unoffered resolution is refused"
    set sixeight [cfg -meter {6 8}]
    check::ok [expr {[groove::setResolution $sixeight 3] eq $sixeight}] \
        "6/8 refuses triplets"
    check::ok [expr {[groove::setResolution $c 2] eq $c}] \
        "the same resolution is a no-op"
}

# ---------------------------------------------------------------- meter

proc test-meter {} {
    puts "\n-- meter changes"

    # 4/4 -> 3/4 at 8ths: the bar shortens from 8 to 6 steps; steps 6 and 7
    # have nowhere to go and are dropped.
    set c [cfg -hits [with [empty 8] 0 0 h 0 4 h 2 6 m]]
    set m [groove::setMeter $c {3 4}]
    check::eq [dict get $m -meter] {3 4} "setMeter sets 3/4"
    check::eq [dict get $m -resolution] 2 "8ths stay 8ths"
    check::eq [groove::stepCount $m] 6 "3/4 at 8ths has six steps"
    check::eq [groove::hit $m 0 0] hard "the downbeat stays"
    check::eq [groove::hit $m 0 4] hard "a hit inside the new bar stays"
    check::eq [groove::hit $m 2 6] . "a hit past the new bar is dropped"

    # 4/4 -> 5/4: the bar lengthens; the new steps are empty.
    set m2 [groove::setMeter [cfg -hits [with [empty 8] 0 0 h]] {5 4}]
    check::eq [groove::stepCount $m2] 10 "5/4 at 8ths has ten steps"
    check::eq [groove::hit $m2 0 0] hard "the downbeat stays in 5/4"
    check::eq [groove::hit $m2 0 8] . "the new steps are empty"

    # 4/4 triplets -> 6/8: 6/8 does not offer triplets, so they become the
    # nearest it does (8ths), and the hits are remapped.
    set t [cfg -resolution 3 -hits [lrepeat 6 [lrepeat 12 .]]]
    set t [groove::setHit [groove::setHit $t 0 0 hard] 0 3 medium]
    set m3 [groove::setMeter $t {6 8}]
    check::eq [dict get $m3 -meter] {6 8} "the meter is 6/8"
    check::eq [dict get $m3 -resolution] 2 "6/8 turns triplets into 8ths"
    check::eq [groove::stepCount $m3] 12 "6/8 at 8ths has twelve steps"
    check::eq [groove::hit $m3 0 0] hard "the downbeat stays"
    check::eq [groove::hit $m3 0 2] medium "the triangle hit moves to an 8th"

    check::ok [expr {[groove::setMeter $c {4 4}] eq $c}] \
        "the same meter is a no-op"
}

# ---------------------------------------------------------------- timing

proc test-offset {} {
    puts "\n-- step offsets"

    set straight [cfg]
    check::near-list [lmap s {0 1 2 3} {groove::stepOffset $straight $s}] \
        {0 0.5 1 1.5} 1e-9 "straight 8ths sit on the half pulse"

    set swung [cfg -swing 0.667]
    check::near-list [lmap s {0 1 2 3} {groove::stepOffset $swung $s}] \
        {0 0.667 1 1.667} 1e-6 "swung 8ths delay the off-beat to 2/3"

    set sixteen [cfg -resolution 4 -swing 0.667 -hits [lrepeat 6 [lrepeat 16 .]]]
    check::near-list [lmap s {0 1 2 3} {groove::stepOffset $sixteen $s}] \
        {0 0.3335 0.5 0.8335} 1e-6 "swung 16ths move the 2nd and 4th"

    set triplets [cfg -resolution 3 -swing 0.75 -hits [lrepeat 6 [lrepeat 12 .]]]
    check::near-list [lmap s {0 1 2 3} {groove::stepOffset $triplets $s}] \
        {0 0.333333 0.666667 1} 1e-6 "triplets never swing"
}

proc test-nearest {} {
    puts "\n-- the nearest step"

    set c [cfg]
    lassign [groove::nearestStep $c 0.0] step ahead
    check::eq $step 0 "on the downbeat the nearest step is 0"
    check::near $ahead 0.0 1e-9 "and nothing is ahead"

    lassign [groove::nearestStep $c 0.6] step ahead
    check::eq $step 1 "just after an off-beat 8th the nearest is step 1"
    check::near $ahead -0.1 1e-9 "which is a little behind"

    lassign [groove::nearestStep $c 3.9] step ahead
    check::eq $step 0 "near the end the grid wraps to step 0"
    check::near $ahead 0.1 1e-9 "which is just ahead"
}

proc test-step-at {} {
    puts "\n-- the step at a pulse"

    set c [cfg]
    check::eq [groove::stepAt $c 0.0] 0 "pulse 0 is step 0"
    check::eq [groove::stepAt $c 0.4] 0 "0.4 is still step 0"
    check::eq [groove::stepAt $c 0.6] 1 "0.6 is step 1"
    check::eq [groove::stepAt $c 1.0] 2 "pulse 1 is step 2"
    check::eq [groove::stepAt $c 3.9] 7 "the last 8th of the bar"
    check::eq [groove::stepAt $c 9.0] 7 "past the bar it clamps to the last step"

    set r4 [cfg -resolution 4 -hits [lrepeat 6 [lrepeat 16 .]]]
    check::eq [groove::stepAt $r4 0.25] 1 "a quarter pulse is step 1 at 16ths"
    check::eq [groove::stepAt $r4 0.5] 2 "a half pulse is step 2 at 16ths"
}

# ---------------------------------------------------------------- pads

proc test-pads {} {
    puts "\n-- pads"

    set c [cfg]
    check::eq [groove::pad $c 0] [list sound0 1.0 0] "pad 0 reads its sound, volume, and choke"
    check::eq [groove::pad $c 9] "" "a pad outside the six reads empty"

    set v [groove::setPadVolume $c 1 0.4]
    check::eq [groove::pad $v 1] [list sound1 0.4 0] "setPadVolume sets the volume"
    check::eq [groove::pad $v 0] [list sound0 1.0 0] "and leaves the other pads"
    check::ok [expr {[groove::setPadVolume $c 1 1.5] eq $c}] "a volume above 1 is refused"
    check::ok [expr {[groove::setPadVolume $c 1 -0.1] eq $c}] "a volume below 0 is refused"
    check::ok [expr {[groove::setPadVolume $c 9 0.5] eq $c}] "a pad outside the six is refused"

    set s [groove::setPadSound $c 2 soundA 3]
    check::eq [groove::pad $s 2] [list soundA 1.0 3] "setPadSound sets the sound and the choke"
    check::eq [groove::pad $s 0] [list sound0 1.0 0] "and leaves the other pads"
    check::ok [expr {[groove::setPadSound $c 2 {} 0] eq $c}] "an empty sound is refused"
    check::ok [expr {[groove::setPadSound $c 2 soundA 70000] eq $c}] \
        "a choke above 65535 is refused"

    # The track carries the pad volume as -gain and the choke group.
    set tracks [groove::padTracks $s]
    lassign [lindex $tracks 2] spec steps
    check::ok [expr {[lsearch -exact $spec -choke] >= 0 && [lsearch -exact $spec 3] >= 0}] \
        "the changed pad's track carries its choke"
    check::ok [expr {[lsearch -exact $spec -gain] >= 0}] "and its gain"

    # A swing setter validates the range.
    check::eq [dict get [groove::setSwing $c 0.667] -swing] 0.667 "setSwing takes a triplet feel"
    check::ok [expr {[groove::setSwing $c 0.4] eq $c}] "0.4 is below the range"
    check::ok [expr {[groove::setSwing $c 0.8] eq $c}] "0.8 is above the range"
}

# ---------------------------------------------------------------- shape

proc test-shape {} {
    puts "\n-- the edited grid still plays"

    foreach c [list [cfg] \
                   [groove::setBars [cfg] 2] \
                   [groove::setMeter [cfg] {7 8}] \
                   [groove::setResolution [cfg] 4]] {
        set spans 1
        set want [groove::stepCount $c]
        foreach pair [groove::padTracks $c] {
            if {[llength [lindex $pair 1]] != $want} { set spans 0 }
        }
        check::ok $spans \
            "every track spans [groove::stepCount $c] steps ([dict get $c -meter], [dict get $c -resolution] x [dict get $c -bars] bar)"
    }
}

# ---------------------------------------------------------------- run

test-cycle
test-clear
test-labels
test-bars
test-resolution
test-meter
test-offset
test-nearest
test-step-at
test-pads
test-shape

puts "\n[expr {${::check::pass} + ${::check::fail}}] tests, ${::check::fail} failed"
if {${::check::fail}} {
    error "${::check::fail} test(s) failed"
}
