# click-edit-check.tcl -- tests for the BasicClick editing model in click.tcl.
#
# These mirror BasicClick.swift's editing methods. They are pure: each takes a
# config and returns a new one, so they need no sound card and no audio
# capability.
#
#   ztcl --allow audio,event,file,channels prototype/ztk/click-edit-check.tcl
#
# Exit status is 0 when every test passes.

source [file join [file dirname [info script]] click.tcl]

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

proc check::fails {script pattern msg} {
    set code [catch {uplevel 1 $script} err]
    set hit [expr {$code && [string match $pattern $err]}]
    check::ok $hit "$msg \[$err\]"
}

# A click with placeholder voices: the editing tests never load or play one.
proc cfg {args} {
    return [click::config -accent {soundA 1.0} -beat {soundB 0.8} \
        -sub {soundC 0.6} {*}$args]
}

# ---------------------------------------------------------------- the cycle

proc test-cycle {} {
    puts "\n-- the level cycle"

    check::eq [click::nextLevel accent] normal "accent steps to normal"
    check::eq [click::nextLevel normal] ghost "normal steps to ghost"
    check::eq [click::nextLevel ghost] mute "ghost steps to mute"
    check::eq [click::nextLevel mute] accent "mute steps back to accent"
    check::fails {click::nextLevel loud} {*bad level*} "an unknown level is refused"

    set c [cfg]
    check::eq [dict get $c -levels] {accent normal normal normal} \
        "4/4 starts accent then normal"

    set c [click::cycleLevel $c 0]
    check::eq [lindex [dict get $c -levels] 0] normal "tap 1 makes beat 1 normal"
    set c [click::cycleLevel $c 0]
    check::eq [lindex [dict get $c -levels] 0] ghost "tap 2 makes it ghost"
    set c [click::cycleLevel $c 0]
    check::eq [lindex [dict get $c -levels] 0] mute "tap 3 makes it mute"
    set c [click::cycleLevel $c 0]
    check::eq [lindex [dict get $c -levels] 0] accent "tap 4 makes it accent again"

    set c [cfg -meter {4 4}]
    set d [click::cycleLevel $c 2]
    check::eq [lindex [dict get $c -levels] 2] normal "cycleLevel returns a new config"
    check::eq [lindex [dict get $d -levels] 2] ghost "leaving the original alone"
    check::ok [expr {[click::cycleLevel $c 9] eq $c}] \
        "a pulse outside the bar leaves the config"
}

# ---------------------------------------------------------------- labels

proc test-labels {} {
    puts "\n-- subdivision labels"

    check::eq [click::subdivisionLabel 1 {4 4}] Off "1 in 4/4 is Off"
    check::eq [click::subdivisionLabel 2 {4 4}] 8ths "2 in 4/4 is 8ths"
    check::eq [click::subdivisionLabel 3 {4 4}] Triplets "3 is Triplets"
    check::eq [click::subdivisionLabel 4 {4 4}] 16ths "4 in 4/4 is 16ths"
    check::eq [click::subdivisionLabel 2 {2 2}] Quarters "2 in 2/2 is Quarters"
    check::eq [click::subdivisionLabel 2 {6 8}] 16ths "2 in 6/8 is 16ths"
    check::eq [click::subdivisionLabel 2 {5 16}] 32nds "2 in 5/16 is 32nds"
}

proc test-options {} {
    puts "\n-- the options a meter offers"

    check::eq [click::subdivisions {4 4}] {1 2 3 4} "4/4 offers every subdivision"
    check::eq [click::subdivisions {3 2}] {1 2 3 4} "3/2 offers every subdivision"
    check::eq [click::subdivisions {6 8}] {1 2} "6/8 offers 16ths"
    check::eq [click::subdivisions {5 16}] {1} "5/16 offers none"

    check::ok [click::swings 2] "8ths swing"
    check::ok [click::swings 4] "16ths swing"
    check::ok [expr {![click::swings 1]}] "quarters do not swing"
    check::ok [expr {![click::swings 3]}] "triplets do not swing"
}

# ---------------------------------------------------------------- groupings

proc test-groupings {} {
    puts "\n-- groupings"

    check::eq [click::groupings {4 4}] {} "4/4 has no grouping"
    check::eq [click::groupings {6 8}] {{3 3}} "6/8 groups as 3+3"
    check::eq [click::groupings {4 8}] {{2 2}} "4/8 groups as 2+2"
    check::eq [click::groupings {5 8}] {{2 3} {3 2}} "5/8 offers 2+3 and 3+2"
    check::eq [click::groupings {7 8}] {{2 2 3} {2 3 2} {3 2 2}} \
        "7/8 offers every order"
    check::eq [click::groupings {9 8}] {{2 2 2 3} {2 2 3 2} {2 3 2 2} {3 2 2 2} {3 3 3}} \
        "9/8 offers every order of 2s and 3s"
    check::eq [click::groupings {12 8}] {{3 3 3 3}} "12/8 groups as 3+3+3+3"

    set c [cfg -meter {7 8}]
    check::eq [dict get $c -grouping] {2 2 3} "7/8 starts on its default grouping"
    check::eq [dict get $c -levels] {accent ghost normal ghost normal ghost ghost} \
        "7/8 starts with group starts normal and the rest ghost"

    set g [click::setGrouping $c {3 2 2}]
    check::eq [dict get $g -grouping] {3 2 2} "setGrouping takes an offered order"
    check::eq [dict get $g -levels] {accent ghost ghost normal ghost normal ghost} \
        "the group starts move with it"
    check::ok [expr {[click::setGrouping $c {2 2 2 1}] eq $c}] \
        "an order that does not fill the bar is refused"
    check::ok [expr {[click::setGrouping $c {2 2 3}] eq $c}] \
        "the same grouping is a no-op"
    check::ok [expr {[click::setGrouping [cfg] {}] eq [cfg]}] \
        "4/4 refuses a grouping"
}

# ---------------------------------------------------------------- subdivision

proc test-subdivision {} {
    puts "\n-- subdivision changes"

    set c [cfg]
    check::eq [dict get [click::setSubdivision $c 4] -subdivision] 4 \
        "setSubdivision takes 16ths"
    check::eq [dict get [click::setSubdivision $c 3] -subdivision] 3 \
        "setSubdivision takes triplets"

    set sixeight [cfg -meter {6 8}]
    check::eq [dict get [click::setSubdivision $sixeight 2] -subdivision] 2 \
        "6/8 takes 16ths"
    check::ok [expr {[click::setSubdivision $sixeight 3] eq $sixeight}] \
        "6/8 refuses triplets"

    set five16 [cfg -meter {5 16}]
    check::ok [expr {[click::setSubdivision $five16 2] eq $five16}] \
        "5/16 refuses 16ths"
}

# ---------------------------------------------------------------- meter

proc test-meter {} {
    puts "\n-- meter changes"

    set c [cfg -subdivision 4]
    check::eq [dict get [click::setMeter $c {6 8}] -subdivision] 1 \
        "4/4's 16ths fall back to Off in 6/8"
    set c7 [click::setMeter $c {7 8}]
    check::eq [dict get $c7 -subdivision] 1 \
        "4/4's 16ths fall back to Off in 7/8 too: the Swift turns it off, it does not pick the nearest"
    check::eq [dict get $c7 -grouping] {2 2 3} "a new meter takes its default grouping"
    check::eq [dict get $c7 -levels] {accent ghost normal ghost normal ghost ghost} \
        "and its defaults"

    set kept [click::setMeter [cfg -subdivision 2] {5 4}]
    check::eq [dict get $kept -subdivision] 2 "5/4 keeps 8ths"

    check::ok [expr {[click::setMeter $c {4 4}] eq $c}] "the same meter is a no-op"
    check::ok [expr {[click::setMeter $c {17 4}] eq $c}] "17 beats is refused"
    check::ok [expr {[click::setMeter $c {5 3}] eq $c}] "a /3 unit is refused"
}

# ---------------------------------------------------------------- swing

proc test-swing {} {
    puts "\n-- swing"

    set c [cfg]
    check::eq [dict get [click::setSwing $c 0.667] -swing] 0.667 \
        "setSwing takes a triplet feel"
    check::ok [expr {[click::setSwing $c 0.4] eq $c}] "0.4 is below the range"
    check::ok [expr {[click::setSwing $c 0.8] eq $c}] "0.8 is above the range"
}

# ---------------------------------------------------------------- shape

proc test-shape {} {
    puts "\n-- the edited click still plays"

    foreach c [list [cfg] \
                   [click::setMeter [cfg] {7 8}] \
                   [click::setSubdivision [cfg] 4] \
                   [click::setGrouping [cfg -meter {7 8}] {3 2 2}]] {
        lassign [dict get $c -meter] beats unit
        set want [expr {$beats * [dict get $c -subdivision]}]
        set spans 1
        set tracks [click::tracks $c]
        foreach {sound steps} $tracks {
            if {[llength $steps] != $want} { set spans 0 }
        }
        check::ok $spans \
            "every track spans $want steps ([dict get $c -meter], [dict get $c -subdivision])"
    }
}

# ---------------------------------------------------------------- run

test-cycle
test-labels
test-options
test-groupings
test-subdivision
test-meter
test-swing
test-shape

puts "\n[expr {${::check::pass} + ${::check::fail}}] tests, ${::check::fail} failed"
if {${::check::fail}} {
    error "${::check::fail} test(s) failed"
}
