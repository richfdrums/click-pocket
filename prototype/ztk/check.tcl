# check.tcl -- tests for the BasicClick -> ztcl::audio mapping.
#
# Runs with no sound card: the device `offline` renders the bytes, so the same
# test gives the same frames on every platform.
#
#   ztcl --allow audio,event,file,channels prototype/ztk/check.tcl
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

# The frame of each rising edge of the left channel. A click is 20-30 ms of
# sound after silence, so a threshold and a run of quiet frames find one onset
# per hit: a sine dips through zero inside a hit, but only for a frame or two.
proc check::onsets {bytes {threshold 300} {quiet 500}} {
    binary scan $bytes s* samples
    set out {}
    set run $quiet
    set prev 0
    set frame 0
    foreach {left right} $samples {
        set amp [expr {abs($left)}]
        if {$amp > $threshold} {
            if {$prev <= $threshold && $run >= $quiet} {
                lappend out $frame
            }
            set run 0
        } else {
            incr run
        }
        set prev $amp
        incr frame
    }
    return $out
}

proc check::count-in {frames low high} {
    set n 0
    foreach f $frames {
        if {$f >= $low && $f < $high} { incr n }
    }
    return $n
}

proc check::now {} {
    dict get [ztcl::audio position] frame
}

# Stop the patterns of the last test and let their voices end, so each test
# starts from silence. The frame clock keeps going; `-in 0` starts the next
# pattern at the current frame, which is frame 0 of the render that follows.
proc check::fresh {} {
    foreach id [ztcl::audio info] {
        if {[dict get [ztcl::audio info $id] type] eq "pattern"} {
            ztcl::audio stop $id
        }
    }
    ztcl::audio render 100
}

proc check::render-onsets {ms} {
    set bytes [ztcl::audio render $ms]
    update
    return [check::onsets $bytes]
}

# ---------------------------------------------------------------- setup

ztcl::audio configure -device offline -rate 48000
set ::accent [ztcl::audio load -wave sine -freq 1500 -length 30 -decay 25 -sustain 0]
set ::beat [ztcl::audio load -wave sine -freq 1000 -length 30 -decay 25 -sustain 0]
set ::sub [ztcl::audio load -wave noise -length 20 -decay 15 -sustain 0]

proc cfg {args} {
    return [click::config -accent [list $::accent 1.0] \
        -beat [list $::beat 0.8] -sub [list $::sub 0.6] {*}$args]
}

# ---------------------------------------------------------------- the model

proc test-model {} {
    puts "\n-- the BasicClick model"

    check::eq [click::levels {4 4} {}] {accent normal normal normal} \
        "4/4 levels: beat 1 accented"
    check::eq [click::levels {7 8} {2 2 3}] \
        {accent ghost normal ghost normal ghost ghost} \
        "7/8 2+2+3 levels: group starts normal, inside ghost"
    check::eq [click::levels {6 8} {}] \
        {accent ghost ghost normal ghost ghost} \
        "6/8 levels: two groups of 3"
    check::eq [click::defaultGrouping 7 8] {2 2 3} "7/8 default grouping"

    check::near [click::swing 0.5] 0.0 0.0001 "swing 0.5 -> 0.0"
    check::near [click::swing 0.667] 0.334 0.001 "swing 0.667 -> 0.334"
    check::near [click::swing 0.75] 0.5 0.0001 "swing 0.75 -> 0.5"

    set c [cfg -meter {4 4} -subdivision 2 -swing 0.5]
    lassign [click::tracks $c] \
        accentSound accentSteps beatSound beatSteps subSound subSteps

    check::eq $accentSound $::accent "accent track keeps its sound"
    check::eq $accentSteps {1.0 . . . . . . .} "accent on beat 1"
    check::eq $beatSteps {. . 0.8000 . 0.8000 . 0.8000 .} \
        "beats 2, 3, 4 at the beat volume"
    check::eq $subSteps {. 0.6000 . 0.6000 . 0.6000 . 0.6000} \
        "8th subdivisions on the off-steps"

    set c [cfg -meter {4 4} -subdivision 1 -levels {accent ghost normal normal}]
    set beatSteps [lindex [click::tracks $c] 3]
    check::eq [lindex $beatSteps 1] 0.2800 "ghost at 0.35 of the beat volume"

    set c [cfg -meter {4 4} -subdivision 1 -levels {mute mute mute mute}]
    set tracks [click::tracks $c]
    check::eq [llength $tracks] 6 "a muted bar still has three tracks"
    check::eq [lindex $tracks 1] {. . . .} "a muted bar has no hits"
}

# ---------------------------------------------------------------- timing

proc test-beats {} {
    puts "\n-- exact frames"

    check::fresh
    set c [cfg -meter {4 4} -subdivision 1]
    set ::frames {}
    set base [check::now]
    click::play $c -tempo 120 \
        -command {apply {{b} {lappend ::frames [dict get $b frame]}}}
    ztcl::audio render 2000
    update
    set rel [lmap f $::frames {expr {$f - $base}}]
    check::near-list $rel {0 24000 48000 72000} 2 \
        "4/4 at 120 BPM: a beat every 24,000 frames"

    check::fresh
    set c [cfg -meter {7 8} -subdivision 1]
    set ::frames {}
    set base [check::now]
    click::play $c -tempo 210 \
        -command {apply {{b} {lappend ::frames [dict get $b frame]}}}
    ztcl::audio render 2000
    update
    set rel [lmap f $::frames {expr {$f - $base}}]
    check::near-list $rel {0 13714 27428 41142 54857 68571 82285} 1 \
        "7/8 at 210 BPM: the eighths of the tick clock"
}

proc test-swing {} {
    puts "\n-- swing"

    check::fresh
    set c [cfg -meter {4 4} -subdivision 2 -swing 0.5]
    click::play $c -tempo 120
    check::near-list [lrange [check::render-onsets 1000] 0 3] \
        {0 12000 24000 36000} 8 "straight 8ths"

    check::fresh
    set c [cfg -meter {4 4} -subdivision 2 -swing 0.667]
    click::play $c -tempo 120
    check::near-list [lrange [check::render-onsets 1000] 0 3] \
        {0 16000 24000 40000} 8 "swung 8ths: the off-beat at 2/3 of the pulse"

    check::fresh
    set c [cfg -meter {4 4} -subdivision 4 -swing 0.5]
    click::play $c -tempo 120
    check::near-list [lrange [check::render-onsets 1000] 0 3] \
        {0 6000 12000 18000} 8 "straight 16ths"

    check::fresh
    set c [cfg -meter {4 4} -subdivision 4 -swing 0.667]
    click::play $c -tempo 120
    check::near-list [lrange [check::render-onsets 1000] 0 3] \
        {0 8000 12000 20000} 8 "swung 16ths: the 2nd and 4th of each 8th"

    check::fresh
    set c [cfg -meter {4 4} -subdivision 3 -swing 0.75]
    click::play $c -tempo 120
    check::near-list [lrange [check::render-onsets 1000] 0 2] \
        {0 8000 16000} 8 "triplets have nothing to swing"
}

proc test-tempo-and-gap {} {
    puts "\n-- tempo and gap"

    check::fresh
    set c [cfg -meter {4 4} -subdivision 1]
    set ::frames {}
    set base [check::now]
    set p [click::play $c -tempo 120 \
        -command {apply {{b} {lappend ::frames [dict get $b frame]}}}]
    ztcl::audio tempo $p 60 -bar 2
    ztcl::audio render 6000
    update
    set rel [lmap f $::frames {expr {$f - $base}}]
    check::near-list $rel {0 24000 48000 72000 96000 144000 192000 240000} 2 \
        "a tempo change exactly at bar 2"

    check::fresh
    set c [cfg -meter {4 4} -subdivision 1]
    click::play $c -tempo 120 -gap {1 1}
    set o [check::render-onsets 8000]
    check::eq [check::count-in $o 0 96000] 4 "gap: bar 1 plays"
    check::eq [check::count-in $o 96000 192000] 0 "gap: bar 2 is silent"
    check::eq [check::count-in $o 192000 288000] 4 "gap: bar 3 plays"
    check::eq [check::count-in $o 288000 384000] 0 "gap: bar 4 is silent"
}

proc test-determinism {} {
    puts "\n-- determinism"

    set c [cfg -meter {4 4} -subdivision 4 -swing 0.667]

    check::fresh
    click::play $c -tempo 120
    set a [ztcl::audio render 500]

    check::fresh
    click::play $c -tempo 120
    set b [ztcl::audio render 500]

    check::ok [string equal $a $b] "two renders of the same script are identical"
}

# ---------------------------------------------------------------- run

test-model
test-beats
test-swing
test-tempo-and-gap
test-determinism

puts "\n[expr {${::check::pass} + ${::check::fail}}] tests, ${::check::fail} failed"
if {${::check::fail}} {
    error "${::check::fail} test(s) failed"
}
