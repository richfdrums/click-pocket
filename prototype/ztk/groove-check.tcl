# groove-check.tcl -- tests for the Groove -> ztcl::audio mapping.
#
# Runs with no sound card: the device `offline` renders the bytes, so the same
# test gives the same frames on every platform. The velocity-layer test writes
# three small WAVs beside this script and removes them again.
#
#   ztcl --allow audio,event,file,channels prototype/ztk/groove-check.tcl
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

# Capture an error and match its message, so the validation tests prove that a
# bad config is refused rather than quietly changed.
proc check::fails {script pattern msg} {
    set code [catch {uplevel 1 $script} err]
    set hit [expr {$code && [string match $pattern $err]}]
    check::ok $hit "$msg \[$err\]"
}

# The frame of each rising edge of the left channel, as in check.tcl: a
# threshold and a run of quiet frames find one onset per hit.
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

# The largest absolute sample of the left channel in a frame window.
proc check::peak {bytes from to} {
    set a [expr {$from * 4}]
    set b [expr {$to * 4 - 1}]
    binary scan [string range $bytes $a $b] s* samples
    set p 0
    set i 0
    foreach x $samples {
        if {$i % 2 == 0} {
            set v [expr {abs($x)}]
            if {$v > $p} { set p $v }
        }
        incr i
    }
    return $p
}

# The zero crossings of the left channel in the first MS of a render. Sine
# layers of 300, 900, and 2700 Hz give about 14, 74, and 254 crossings in
# 50 ms, so this tells the layers apart.
proc check::crossings {bytes ms} {
    set n [expr {$ms * 48}]
    binary scan [string range $bytes 0 [expr {$n * 4 - 1}]] s* samples
    set prev 0
    set c 0
    set i 0
    foreach x $samples {
        if {$i % 2 == 0} {
            if {$prev != 0 && (($x >= 0) != ($prev >= 0))} { incr c }
            set prev $x
        }
        incr i
    }
    return $c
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
# starts from silence. A pattern started with `-in 0` then begins at the
# current frame, which is frame 0 of the render that follows.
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

# Six rows for a one-pad pattern: row `pad` holds TOKEN on every step, the
# others are rests.
proc check::rows {steps token {pad 0}} {
    set rows [lrepeat 6 [lrepeat $steps .]]
    lset rows $pad [lrepeat $steps $token]
    return $rows
}

# ---------------------------------------------------------------- setup

ztcl::audio configure -device offline -rate 48000

set ::kick   [ztcl::audio load -wave sine -freq 80 -length 120 -decay 110 -sustain 0]
set ::snare  [ztcl::audio load -wave noise -length 90 -decay 80 -sustain 0]
set ::hat    [ztcl::audio load -wave noise -length 30 -decay 25 -sustain 0]
set ::shaker [ztcl::audio load -wave noise -length 40 -decay 35 -sustain 0]
set ::cowbell [ztcl::audio load -wave square -freq 800 -length 90 -decay 80 -sustain 0]
set ::conga  [ztcl::audio load -wave sine -freq 300 -length 90 -decay 80 -sustain 0]

set ::pads [list \
    [list $::kick 1.0 0] \
    [list $::snare 0.9 0] \
    [list $::hat 0.7 1] \
    [list $::shaker 0.6 0] \
    [list $::cowbell 0.6 0] \
    [list $::conga 0.8 0]]

proc cfg {args} {
    return [groove::config -pads $::pads {*}$args]
}

# The timing tests use a 30 ms blip, so a hit's tail cannot hide the next one
# when the steps are closer than the kick's 120 ms ring.
set ::blip [ztcl::audio load -wave sine -freq 1500 -length 30 -decay 25 -sustain 0]
proc blip-cfg {args} {
    set pads [lreplace $::pads 0 0 [list $::blip 1.0 0]]
    return [groove::config -pads $pads {*}$args]
}

# ---------------------------------------------------------------- the model

proc test-model {} {
    puts "\n-- the Groove model"

    check::eq [groove::resolutions {4 4}] {2 3 4} \
        "4/4 offers 8ths, triplets, and 16ths"
    check::eq [groove::resolutions {2 2}] {2 3 4} \
        "2/2 offers the same grid"
    check::eq [groove::resolutions {6 8}] {1 2} \
        "6/8 offers 8ths and 16ths"
    check::eq [groove::resolutions {5 16}] {1} \
        "5/16 offers 16ths only"

    set rock [groove::rock]
    check::eq [llength $rock] 6 "the rock beat has a row per pad"
    check::eq [lindex $rock 0] {h . . . h . . .} "kick on 1 and 3"
    check::eq [lindex $rock 1] {. . h . . . h .} "snare on 2 and 4"
    check::eq [lindex $rock 2] {h m h m h m h m} "hats alternate hard and medium"
    check::eq [lindex $rock 5] {. . . . . . . .} "the last pad is empty"

    set c [cfg]
    check::eq [dict get $c -meter] {4 4} "default meter is 4/4"
    check::eq [dict get $c -bars] 1 "default is one bar"
    check::eq [dict get $c -resolution] 2 "default resolution is 8ths"
    check::eq [dict get $c -swing] 0.5 "default swing is straight"
    check::eq [dict get $c -hits] [list \
        {hard . . . hard . . .} \
        {. . hard . . . hard .} \
        {hard medium hard medium hard medium hard medium} \
        {. . . . . . . .} \
        {. . . . . . . .} \
        {. . . . . . . .}] "the default hits are the rock beat"

    set pairs [groove::padTracks $c]
    check::eq [llength $pairs] 6 "one track per pad"
    lassign [lindex $pairs 0] spec steps
    check::eq $spec [list $::kick -gain 1.0] "the kick track carries its volume"
    check::eq $steps {1.0 . . . 1.0 . . .} "the kick plays hard on 1 and 3"
    lassign [lindex $pairs 1] spec steps
    check::eq $steps {. . 1.0 . . . 1.0 .} "the snare plays hard on 2 and 4"
    lassign [lindex $pairs 2] spec steps
    check::eq $spec [list $::hat -choke 1 -gain 0.7] \
        "the hat track carries its choke group and volume"
    check::eq $steps {1.0 0.7000 1.0 0.7000 1.0 0.7000 1.0 0.7000} \
        "the hat steps are the velocity gains"

    check::eq [llength [groove::tracks $c]] 12 \
        "six SOUND STEPS pairs flatten to twelve elements"
}

proc test-velocities {} {
    puts "\n-- velocities and steps"

    check::eq [groove::velocity .] . "a dot is a rest"
    check::eq [groove::velocity -] . "a dash is a rest"
    check::eq [groove::velocity 0] . "a zero is a rest"
    check::eq [groove::velocity S] soft "s is soft"
    check::eq [groove::velocity m] medium "m is medium"
    check::eq [groove::velocity H] hard "h is hard"
    check::eq [groove::velocity soft] soft "soft is soft"
    check::eq [groove::velocity medium] medium "medium is medium"
    check::eq [groove::velocity hard] hard "hard is hard"

    check::eq [groove::num 0] . "a gain of 0 is a rest"
    check::eq [groove::num 0.4] 0.4000 "soft is 0.4000"
    check::eq [groove::num 0.7] 0.7000 "medium is 0.7000"
    check::eq [groove::num 1.0] 1.0 "hard is 1.0"

    set c [cfg -hits [check::rows 8 s]]
    set steps [lindex [groove::padTracks $c] 0 1]
    check::eq [lindex $steps 0] 0.4000 "a soft hit writes the soft gain"

    check::near [groove::swing 0.5] 0.0 0.0001 "swing 0.5 -> 0.0"
    check::near [groove::swing 0.667] 0.334 0.001 "swing 0.667 -> 0.334"
    check::near [groove::swing 0.75] 0.5 0.0001 "swing 0.75 -> 0.5"

    set c [cfg -resolution 3 -swing 0.75]
    check::near [groove::swingFor $c] 0.0 0.0001 "triplets do not swing"
    set c [cfg -resolution 2 -swing 0.667]
    check::near [groove::swingFor $c] 0.334 0.001 "8ths swing"
    set c [cfg -meter {6 8} -resolution 1 -swing 0.75]
    check::near [groove::swingFor $c] 0.0 0.0001 "8th-note pulses in /8 do not swing"
}

proc test-bars-and-meters {} {
    puts "\n-- bars and meters"

    set sixteen [lrepeat 16 .]
    set two [lrepeat 6 $sixteen]
    lset two 0 [list h . . . . . . . h . . . . . . .]
    set c [cfg -bars 2 -hits $two]
    check::eq [dict get $c -bars] 2 "two bars"
    set steps [lindex [groove::padTracks $c] 0 1]
    check::eq [llength $steps] 16 "two 4/4 bars at 8ths have sixteen steps"
    check::eq [lindex $steps 8] 1.0 "the second bar repeats the kick"

    set c [cfg -meter {7 8} -resolution 2 -hits {}]
    set steps [lindex [groove::padTracks $c] 0 1]
    check::eq [llength $steps] 14 "7/8 at 8ths has fourteen steps"

    set c [cfg -meter {6 8} -resolution 1 -hits {}]
    set steps [lindex [groove::padTracks $c] 0 1]
    check::eq [llength $steps] 6 "6/8 at 8th pulses has six steps"

    check::fails {cfg -resolution 1} "*bad resolution*" \
        "4/4 refuses an 8th-pulse resolution of 1"
    check::fails {cfg -meter {7 8} -resolution 3} "*bad resolution*" \
        "7/8 refuses triplets"
}

proc test-validation {} {
    puts "\n-- validation"

    check::fails {groove::config -pads {{s 1} {s 1}}} "*expected 6 pads*" \
        "five pads are refused"
    check::fails {groove::config -pads [lreplace $::pads 0 0 [list $::kick 1.5]]} \
        "*bad pad volume*" "a volume above 1 is refused"
    check::fails {groove::config -pads [lreplace $::pads 0 0 [list $::kick 1 -1]]} \
        "*bad pad choke*" "a negative choke group is refused"
    check::fails {cfg -resolution 5} "*bad resolution*" "a resolution of 5 is refused"
    check::fails {cfg -meter {4 3}} "*the unit must be*" "a unit of 3 is refused"
    check::fails {cfg -meter {17 4}} "*the beats must be*" "17 beats are refused"
    check::fails {cfg -bars 3} "*bad bars*" "three bars are refused"
    check::fails {cfg -swing 0.9} "*bad swing*" "a swing of 0.9 is refused"

    set short [lrepeat 6 [list h .]]
    check::fails {cfg -hits $short} "*expected 8 steps*" "a short row is refused"
    set five [lrange [lrepeat 6 [lrepeat 8 .]] 1 end]
    check::fails {cfg -hits $five} "*a row for each of 6 pads*" \
        "five rows are refused"

    set bad [lrepeat 6 [lrepeat 8 .]]
    lset bad 0 {loud . . . . . . .}
    check::fails {cfg -hits $bad} {*bad hit "loud"*} "an unknown hit is refused"

    check::fails {groove::config -meter} "*expected -option value pairs*" \
        "an option without a value is refused"
    check::fails {groove::config -tempo 120} "*bad option*" \
        "an unknown option is refused"
    check::fails {groove::play [cfg] -temp 120} "*bad option*" \
        "play refuses an unknown option"
}

# ---------------------------------------------------------------- timing

proc test-grid {} {
    puts "\n-- the grid"

    check::fresh
    set c [blip-cfg -hits [check::rows 8 h]]
    groove::play $c -tempo 120
    check::near-list [lrange [check::render-onsets 1000] 0 3] \
        {0 12000 24000 36000} 8 "one bar of 8ths: a hit every 12,000 frames"

    check::fresh
    set c [blip-cfg -resolution 4 -hits [check::rows 16 h]]
    groove::play $c -tempo 120
    check::near-list [lrange [check::render-onsets 1000] 0 3] \
        {0 6000 12000 18000} 8 "one bar of 16ths: a hit every 6,000 frames"

    check::fresh
    set c [blip-cfg -bars 2 -hits [check::rows 16 h]]
    groove::play $c -tempo 120
    set o [check::render-onsets 3900]
    check::eq [llength $o] 16 "two bars of 8ths play sixteen hits"
    check::near [lindex $o 8] 96000 8 "bar 2 starts at 96,000 frames"
    check::near [lindex $o end] 180000 8 "the last 8th is at 180,000 frames"

    check::fresh
    set c [blip-cfg -meter {7 8} -resolution 2 -hits [check::rows 14 h]]
    groove::play $c -tempo 210
    check::near-list [lrange [check::render-onsets 1100] 0 3] \
        {0 6857 13714 20571} 8 "7/8 at 210 BPM: 8th steps of 6,857 frames"
}

proc test-swing {} {
    puts "\n-- swing"

    check::fresh
    set c [blip-cfg -hits [check::rows 8 h]]
    groove::play $c -tempo 120
    check::near-list [lrange [check::render-onsets 1000] 0 3] \
        {0 12000 24000 36000} 8 "straight 8ths"

    check::fresh
    set c [blip-cfg -swing 0.667 -hits [check::rows 8 h]]
    groove::play $c -tempo 120
    check::near-list [lrange [check::render-onsets 1000] 0 3] \
        {0 16000 24000 40000} 8 "swung 8ths: the off-beat at 2/3 of the pulse"

    check::fresh
    set c [blip-cfg -resolution 4 -swing 0.667 -hits [check::rows 16 h]]
    groove::play $c -tempo 120
    check::near-list [lrange [check::render-onsets 1000] 0 3] \
        {0 8000 12000 20000} 8 "swung 16ths: the 2nd and 4th of each 8th"

    check::fresh
    set c [blip-cfg -resolution 3 -swing 0.75 -hits [check::rows 12 h]]
    groove::play $c -tempo 120
    check::near-list [lrange [check::render-onsets 1000] 0 2] \
        {0 8000 16000} 8 "triplets have nothing to swing"
}

proc test-choke {} {
    puts "\n-- choke groups"

    set long  [ztcl::audio load -wave sine -freq 500 -length 400 -decay 0 -sustain 1]
    set short [ztcl::audio load -wave sine -freq 2000 -length 30 -decay 25 -sustain 0]

    # The long hit starts on step 0 and rings for 400 ms. The short hit on step
    # 2 (frame 6,000) chokes it when both share group 1.
    set hits [lrepeat 6 [lrepeat 16 .]]
    lset hits 0 [lreplace [lrepeat 16 .] 0 0 h]
    lset hits 1 [lreplace [lrepeat 16 .] 2 2 h]

    foreach {group want} {1 0 0 32767} {
        set pads [list \
            [list $long 1.0 $group] [list $short 1.0 $group] \
            [list $::hat 1.0 0] [list $::hat 1.0 0] \
            [list $::hat 1.0 0] [list $::hat 1.0 0]]
        check::fresh
        set c [groove::config -pads $pads -resolution 4 -hits $hits]
        groove::play $c -tempo 120
        set b [ztcl::audio render 1000]
        update
        set before [check::peak $b 6000 11500]
        set after [check::peak $b 14000 19000]
        set word [expr {$group ? "cut" : "kept"}]
        check::ok [expr {$before > 0 && $after == $want}] \
            "choke group $group: the ring is $word (before $before, after $after)"
    }
}

# ---------------------------------------------------------------- layers

proc check::write-wav {path freq ms} {
    set rate 48000
    set n [expr {$ms * $rate / 1000}]
    set pcm {}
    for {set i 0} {$i < $n} {incr i} {
        lappend pcm [expr {int(12000 * sin(2 * 3.141592653589793 * $freq * $i / $rate))}]
    }
    set data [binary format s* $pcm]
    set header [binary format a4ia4a4issiissa4i \
        RIFF [expr {36 + [string length $data]}] WAVE "fmt " 16 1 1 \
        $rate [expr {$rate * 2}] 2 16 "data" [string length $data]]
    set f [open $path wb]
    puts -nonewline $f $header
    puts -nonewline $f $data
    close $f
}

proc test-layers {} {
    puts "\n-- velocity layers"

    set dir [file join [file dirname [info script]] .groove-check]
    file delete -force $dir
    file mkdir $dir
    check::write-wav [file join $dir soft.wav] 300 200
    check::write-wav [file join $dir med.wav] 900 200
    check::write-wav [file join $dir hard.wav] 2700 200

    set layered [ztcl::audio load -layers [list \
        0.4 [list [file join $dir soft.wav]] \
        0.7 [list [file join $dir med.wav]] \
        1.0 [list [file join $dir hard.wav]]]]
    check::eq [dict get [ztcl::audio info $layered] type] sound \
        "the layered sound loads"

    # The pad is quiet (0.2) while the velocity stays 0.4/0.7/1.0. If the
    # engine picked the layer from the product, every hit would pick the soft
    # layer; each velocity must reach its own layer through the track gain.
    set silent [ztcl::audio load -wave sine -freq 100 -length 5 -decay 4 -sustain 0]
    set pads [list [list $layered 0.2 0]]
    for {set i 1} {$i < 6} {incr i} { lappend pads [list $silent 1.0 0] }

    set before {soft soft 5 30 medium medium 50 100 hard hard 200 320}
    foreach {label token lo hi} $before {
        check::fresh
        set c [groove::config -pads $pads -hits [check::rows 8 $token]]
        groove::play $c -tempo 120
        set b [ztcl::audio render 200]
        update
        set x [check::crossings $b 50]
        check::ok [expr {$x >= $lo && $x <= $hi}] \
            "$label at pad gain 0.2 picks its own layer ($x crossings)"
    }

    file delete -force $dir
}

proc test-determinism {} {
    puts "\n-- determinism"

    set c [cfg -swing 0.667]

    check::fresh
    groove::play $c -tempo 120
    set a [ztcl::audio render 500]

    check::fresh
    groove::play $c -tempo 120
    set b [ztcl::audio render 500]

    check::ok [string equal $a $b] "two renders of the same groove are identical"
}

# ---------------------------------------------------------------- run

test-model
test-velocities
test-bars-and-meters
test-validation
test-grid
test-swing
test-choke
test-layers
test-determinism

puts "\n[expr {${::check::pass} + ${::check::fail}}] tests, ${::check::fail} failed"
if {${::check::fail}} {
    error "${::check::fail} test(s) failed"
}
