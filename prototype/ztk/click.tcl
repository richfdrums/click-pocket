# click.tcl -- ClickPocket's BasicClick as a ztcl::audio pattern.
#
# ClickPocket compiles its settings to a `Pattern` (one cycle of hits) and lets the
# Swift engine schedule it. This file does the same job in Tcl: `click::tracks`
# turns a BasicClick-shaped config into the `TRACKS` list of `ztcl::audio pattern`,
# and `click::play` starts it.
#
# The mapping is deliberately one-to-one with ClickPocket/Engine/BasicClick.swift:
#
#   BasicClick                 ztcl::audio
#   ----------                 -----------
#   meter.beats / meter.unit   -meter BEATS/UNIT   (the tempo counts that note)
#   subdivision.stepsPerPulse  -subdivision N
#   swing (0.5..0.75)          -swing 2*(r-0.5)
#   levels[pulse]              a numeric gain on the step at the pulse
#   accent/beat/sub voices     one track each
#   Pattern.length (pulses)    the step count of the tracks, `-bars` for more
#   Gap {play mute}            -gap {play mute}
#
# Usage:
#
#   set accent [ztcl::audio load -wave sine -freq 1500 -length 30 -decay 25 -sustain 0]
#   set beat   [ztcl::audio load -wave sine -freq 1000 -length 30 -decay 25 -sustain 0]
#   set sub    [ztcl::audio load -wave noise -length 20 -decay 15 -sustain 0]
#
#   set cfg [click::config -meter {4 4} -subdivision 2 -swing 0.667 \
#       -accent [list $accent 1.0] -beat [list $beat 0.8] -sub [list $sub 0.6]]
#   set p [click::play $cfg -tempo 120]
#
# Every option is a plain Tcl list or number, as the rest of ztcl::audio.

namespace eval click {
    # ClickPocket's BasicClick.ghostGain.
    variable ghostGain 0.35
    # ClickPocket's BasicClick.swingRange.
    variable swingRange {0.5 0.75}
}

# click::config ?-option value ...?
#
#   -meter {BEATS UNIT}     4 4 by default
#   -grouping {2 2 3}       the group sizes of a /8 or /16 meter; empty is the default
#   -levels {accent ...}    one per pulse; empty is the meter's default
#   -subdivision N          1, 2, 3, or 4 steps per pulse; 1 by default
#   -swing R                0.5 straight, 0.667 triplet, 0.75 hard
#   -bars N                 how many bars the tracks hold; 1 by default
#   -accent {SOUND GAIN}    a ztcl sound id and its volume
#   -beat {SOUND GAIN}
#   -sub {SOUND GAIN}
proc click::config {args} {
    array set o {
        -meter {4 4} -grouping {} -levels {} -subdivision 1 -swing 0.5
        -bars 1 -accent {} -beat {} -sub {}
    }
    if {[llength $args] % 2} {
        error "expected -option value pairs, got \"$args\""
    }
    array set o $args

    lassign $o(-meter) beats unit
    if {![string is integer -strict $beats] || $beats < 1 || $beats > 16} {
        error "bad meter \"$o(-meter)\": the beats must be 1 to 16"
    }
    if {$unit ni {2 4 8 16}} {
        error "bad meter \"$o(-meter)\": the unit must be 2, 4, 8, or 16"
    }
    if {$o(-subdivision) ni {1 2 3 4}} {
        error "bad subdivision \"$o(-subdivision)\": must be 1, 2, 3, or 4"
    }
    lassign $::click::swingRange low high
    if {![string is double -strict $o(-swing)] || $o(-swing) < $low || $o(-swing) > $high} {
        error "bad swing \"$o(-swing)\": must be $low to $high"
    }
    if {![string is integer -strict $o(-bars)] || $o(-bars) < 1} {
        error "bad bars \"$o(-bars)\": must be 1 or more"
    }
    foreach voice {accent beat sub} {
        if {[llength $o(-$voice)] != 2} {
            error "bad -$voice \"$o(-$voice)\": expected {SOUND GAIN}"
        }
        lassign $o(-$voice) sound gain
        if {![string is double -strict $gain] || $gain < 0 || $gain > 1} {
            error "bad -$voice gain \"$gain\": must be 0 to 1"
        }
    }

    if {$o(-grouping) eq ""} {
        set o(-grouping) [click::defaultGrouping $beats $unit]
    }
    if {[llength $o(-levels)] == 0} {
        set o(-levels) [click::levels $o(-meter) $o(-grouping)]
    }
    if {[llength $o(-levels)] != $beats} {
        error "bad -levels \"$o(-levels)\": expected one level for each of $beats pulses"
    }
    foreach level $o(-levels) {
        if {$level ni {accent normal ghost mute}} {
            error "bad level \"$level\": must be accent, normal, ghost, or mute"
        }
    }

    return [array get o]
}

# click::defaultGrouping BEATS UNIT -- Meter.defaultGrouping.
proc click::defaultGrouping {beats unit} {
    if {$unit < 8} { return {} }
    if {$beats <= 3} { return [list $beats] }
    if {$beats % 3 == 0} { return [lrepeat [expr {$beats / 3}] 3] }
    if {$beats % 2 == 0} { return [lrepeat [expr {$beats / 2}] 2] }
    return [concat [lrepeat [expr {($beats - 3) / 2}] 2] [list 3]]
}

# click::starts GROUPING -- the pulses that start a group, 0 included.
proc click::starts {grouping} {
    set starts [list 0]
    set sum 0
    foreach size [lrange $grouping 0 end-1] {
        incr sum $size
        lappend starts $sum
    }
    return $starts
}

# click::levels METER GROUPING -- Meter's default levels: beat 1 accented, the
# other group starts normal and the pulses inside a group ghost. An empty
# grouping means the meter's default.
proc click::levels {meter grouping} {
    lassign $meter beats unit
    if {$grouping eq ""} {
        set grouping [click::defaultGrouping $beats $unit]
    }
    set starts [click::starts $grouping]
    set out {}
    for {set pulse 0} {$pulse < $beats} {incr pulse} {
        if {$pulse == 0} {
            lappend out accent
        } elseif {$unit >= 8} {
            lappend out [expr {[lsearch -exact $starts $pulse] >= 0 ? "normal" : "ghost"}]
        } else {
            lappend out normal
        }
    }
    return $out
}

# ---------------------------------------------------------------- editing
#
# These mirror BasicClick.swift's editing methods. A click config is a plain
# dict, so each takes one and returns a new one instead of mutating it:
#
#   set cfg [click::cycleLevel $cfg 2]
#
# The Swift resets the grouping and levels on a meter change, keeps the
# subdivision only when the new meter offers it, and cycles a beat through
# accent → normal → ghost → mute → accent.

# click::validMeter METER -- Meter.beatRange and Meter.units.
proc click::validMeter {meter} {
    lassign $meter beats unit
    return [expr {[llength $meter] == 2
        && [string is integer -strict $beats] && $beats >= 1 && $beats <= 16
        && $unit in {2 4 8 16}}]
}

# click::subdivisions METER -- Subdivision.options(for:): /2 and /4 offer all,
# /8 only 16ths, and /16 none.
proc click::subdivisions {meter} {
    lassign $meter beats unit
    switch -- $unit {
        2 - 4 { return {1 2 3 4} }
        8     { return {1 2} }
        default { return {1} }
    }
}

# click::subdivisionLabel N METER -- Subdivision.label(in:).
proc click::subdivisionLabel {n meter} {
    lassign $meter beats unit
    switch -- $n {
        1 { return Off }
        3 { return Triplets }
        default {
            switch -- [expr {$unit * $n}] {
                4  { return Quarters }
                8  { return 8ths }
                16 { return 16ths }
                default { return 32nds }
            }
        }
    }
}

# click::swings N -- Subdivision.swings: 2 and 4 steps have an off-beat.
proc click::swings {n} {
    return [expr {$n == 2 || $n == 4}]
}

# click::compositions N -- Meter.compositions(of:): every order of 2s and 3s
# that fills N pulses.
proc click::compositions {n} {
    if {$n == 0} { return [list {}] }
    set out {}
    foreach part {2 3} {
        if {$part <= $n} {
            foreach rest [click::compositions [expr {$n - $part}]] {
                lappend out [linsert $rest 0 $part]
            }
        }
    }
    return $out
}

# click::groupings METER -- Meter.groupings: nothing for /4, the default for an
# even or short grouped meter, and every composition for 5 and up odd.
proc click::groupings {meter} {
    lassign $meter beats unit
    if {$unit < 8} { return {} }
    if {$beats % 2 == 1 && $beats >= 5} { return [click::compositions $beats] }
    return [list [click::defaultGrouping $beats $unit]]
}

# click::setMeter CONFIG METER -- a new meter resets the grouping and accents to
# its defaults, and turns off a subdivision it does not offer.
proc click::setMeter {cfg newMeter} {
    if {![click::validMeter $newMeter]} { return $cfg }
    if {$newMeter eq [dict get $cfg -meter]} { return $cfg }
    lassign $newMeter beats unit
    set grouping [click::defaultGrouping $beats $unit]
    dict set cfg -meter $newMeter
    dict set cfg -grouping $grouping
    dict set cfg -levels [click::levels $newMeter $grouping]
    if {[dict get $cfg -subdivision] ni [click::subdivisions $newMeter]} {
        dict set cfg -subdivision 1
    }
    return $cfg
}

# click::setGrouping CONFIG GROUPING -- an offered grouping, with the accents
# its group starts imply.
proc click::setGrouping {cfg newGrouping} {
    if {$newGrouping eq [dict get $cfg -grouping]} { return $cfg }
    if {$newGrouping ni [click::groupings [dict get $cfg -meter]]} { return $cfg }
    dict set cfg -grouping $newGrouping
    dict set cfg -levels [click::levels [dict get $cfg -meter] $newGrouping]
    return $cfg
}

# click::setSubdivision CONFIG N -- a subdivision the meter offers.
proc click::setSubdivision {cfg n} {
    if {$n ni [click::subdivisions [dict get $cfg -meter]]} { return $cfg }
    dict set cfg -subdivision $n
    return $cfg
}

# click::setSwing CONFIG R -- a swing ratio in BasicClick.swingRange.
proc click::setSwing {cfg r} {
    lassign $::click::swingRange low high
    if {![string is double -strict $r] || $r < $low || $r > $high} { return $cfg }
    dict set cfg -swing $r
    return $cfg
}

# click::nextLevel LEVEL -- BeatLevel.next, in allCases order.
proc click::nextLevel {level} {
    switch -- $level {
        accent { return normal }
        normal { return ghost }
        ghost  { return mute }
        mute   { return accent }
        default { error "bad level \"$level\": must be accent, normal, ghost, or mute" }
    }
}

# click::cycleLevel CONFIG PULSE -- the click after one tap of a beat:
# accent → normal → ghost → mute → accent. A pulse outside the bar leaves it.
proc click::cycleLevel {cfg pulse} {
    set levels [dict get $cfg -levels]
    if {$pulse < 0 || $pulse >= [llength $levels]} { return $cfg }
    lset levels $pulse [click::nextLevel [lindex $levels $pulse]]
    dict set cfg -levels $levels
    return $cfg
}

# click::swing R -- ClickPocket's off-step ratio to ztcl's delay: 2*(r-0.5).
#
# ClickPocket stores where the off-step falls in its pair (0.5 straight, 0.667
# triplet, 0.75 hard). ztcl delays the second step by a fraction of a step, so
# the same feel is half the distance from straight.
proc click::swing {r} {
    set s [expr {2.0 * ($r - 0.5)}]
    if {$s < 0} { return 0.0 }
    if {$s > 0.5} { return 0.5 }
    return $s
}

# click::swingFor CONFIG -- 0 when the subdivision has nothing to swing.
proc click::swingFor {cfg} {
    set div [dict get $cfg -subdivision]
    if {$div != 2 && $div != 4} { return 0.0 }
    return [click::swing [dict get $cfg -swing]]
}

# click::num V -- a gain as a ztcl step: a rest at 0, else a decimal.
proc click::num {v} {
    if {$v <= 0} { return . }
    if {$v >= 1} { return 1.0 }
    return [format %.4f $v]
}

# click::tracks CONFIG -- the TRACKS list of `ztcl::audio pattern`.
#
# Three tracks (accent, beat, subdivision) always span the whole cycle, so a
# muted bar still keeps the pattern's length. TRACKS is one flat list of
# SOUND STEPS pairs, as a dict: `SOUND STEPS SOUND STEPS ...`. A track's steps
# are `.` or a numeric gain; ClickPocket's voice volume is already applied.
proc click::tracks {cfg} {
    lassign [dict get $cfg -meter] beats unit
    set grouping [dict get $cfg -grouping]
    set levels [dict get $cfg -levels]
    set div [dict get $cfg -subdivision]
    set bars [dict get $cfg -bars]
    set total [expr {$beats * $div * $bars}]

    lassign [dict get $cfg -accent] accentSound accentGain
    lassign [dict get $cfg -beat] beatSound beatGain
    lassign [dict get $cfg -sub] subSound subGain

    set accentSteps [lrepeat $total .]
    set beatSteps [lrepeat $total .]
    set subSteps [lrepeat $total .]

    for {set pulse 0} {$pulse < $beats * $bars} {incr pulse} {
        set inBar [expr {$pulse % $beats}]
        set level [lindex $levels $inBar]
        set base [expr {$pulse * $div}]
        switch -- $level {
            accent { set accentSteps [lset accentSteps $base [click::num $accentGain]] }
            normal { set beatSteps [lset beatSteps $base [click::num $beatGain]] }
            ghost  {
                set beatSteps [lset beatSteps $base \
                    [click::num [expr {$beatGain * $::click::ghostGain}]]]
            }
            mute   {}
        }
        for {set step 1} {$step < $div} {incr step} {
            set subSteps [lset subSteps [expr {$base + $step}] [click::num $subGain]]
        }
    }

    return [concat \
        [list $accentSound $accentSteps] \
        [list $beatSound $beatSteps] \
        [list $subSound $subSteps]]
}

# click::play CONFIG ?-tempo BPM? ?-gap {PLAY MUTE}? ?-loop BARS? ?-countin BARS?
#                         ?-in MS? ?-at FRAME? ?-command SCRIPT?
#
# Starts the pattern and gives its id, as `ztcl::audio pattern` does.
proc click::play {cfg args} {
    array set o {
        -tempo 120 -gap {} -loop 0 -countin 0 -in 0 -at {} -command {}
    }
    if {[llength $args] % 2} {
        error "expected -option value pairs, got \"$args\""
    }
    array set o $args

    lassign [dict get $cfg -meter] beats unit
    set opts [list -tempo $o(-tempo) -meter "$beats/$unit" \
        -subdivision [dict get $cfg -subdivision]]

    set swing [click::swingFor $cfg]
    if {$swing > 0} { lappend opts -swing $swing }
    if {$o(-gap) ne ""} { lappend opts -gap $o(-gap) }
    if {$o(-loop) > 0} { lappend opts -loop $o(-loop) }
    if {$o(-countin) > 0} { lappend opts -countin $o(-countin) }
    if {$o(-command) ne ""} { lappend opts -command $o(-command) }
    if {$o(-at) ne ""} {
        lappend opts -at $o(-at)
    } else {
        lappend opts -in $o(-in)
    }

    return [ztcl::audio pattern [click::tracks $cfg] {*}$opts]
}
