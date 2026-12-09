# groove.tcl -- ClickPocket's Groove as a ztcl::audio pattern.
#
# ClickPocket's groove is 6 pads, a grid of 1 or 2 bars at one resolution, and
# a velocity (soft, medium, hard) on each hit. It compiles to the same `Pattern`
# the basic click does, so this file does the same job in Tcl: `groove::tracks`
# turns a Groove-shaped config into the `TRACKS` list of `ztcl::audio pattern`,
# and `groove::play` starts it.
#
# The mapping is one-to-one with ClickPocket/Engine/Groove.swift:
#
#   Groove                      ztcl::audio
#   ------                      -----------
#   meter.beats / meter.unit    -meter BEATS/UNIT
#   stepsPerPulse               -subdivision N
#   swing (0.5..0.75)           -swing 2*(r-0.5), only for 2 and 4 steps
#   one row of hits per pad     one track per pad
#   Velocity.gain (0.4, 0.7, 1) the step's gain; with `load -layers` it picks
#                               the layer, without one it scales the sample
#   Pad.volume                  the track's -gain (scales, never picks a layer)
#   Pad.sound.chokeGroup        the track's -choke (0 omits it)
#   Pattern.length (pulses)     the step count of the tracks, `-bars` for more
#
# The pad sounds are ztcl sound ids, so load them first:
#
#   set kick  [ztcl::audio load -layers {0.4 {kick-soft.wav} 0.7 {kick-med.wav} 1.0 {kick-hard.wav}}]
#   set snare [ztcl::audio load -layers {0.4 {snare-soft.wav} ...}]
#   set hat   [ztcl::audio load -wave noise -length 20 -decay 15 -sustain 0]
#
#   set pads [list [list $kick 1.0 0] [list $snare 0.9 0] [list $hat 0.7 1] ...]
#   set cfg [groove::config -meter {4 4} -resolution 2 -pads $pads \
#       -hits [groove::rock]]
#   set p [groove::play $cfg -tempo 120]
#
# A pad is {SOUND VOLUME ?CHOKE?}; CHOKE is 0 when it is omitted. A hit is
# `.` (a rest), or soft / medium / hard (s / m / h also work).

namespace eval groove {
    # Groove.padCount.
    variable padCount 6
    # Groove.barChoices.
    variable barChoices {1 2}
    # BasicClick.swingRange, shared with the groove.
    variable swingRange {0.5 0.75}
    # Velocity.gain.
    variable velocityGain [dict create soft 0.4 medium 0.7 hard 1.0]
}

# groove::resolutions METER -- Groove.resolutions: the steps per pulse a meter
# offers. 8ths, triplets or 16ths in /4; 8ths or 16ths in /8; 16ths in /16.
proc groove::resolutions {meter} {
    lassign $meter beats unit
    if {$unit <= 4} { return {2 3 4} }
    if {$unit == 8} { return {1 2} }
    return {1}
}

# groove::rock -- the default grid of Groove.init(): kick on 1 and 3, snare on
# 2 and 4, 8th-note hats. 4/4, 1 bar, resolution 2.
proc groove::rock {} {
    return [list \
        {h . . . h . . .} \
        {. . h . . . h .} \
        {h m h m h m h m} \
        {. . . . . . . .} \
        {. . . . . . . .} \
        {. . . . . . . .}]
}

# groove::velocity V -- a hit token, or "." for a rest.
proc groove::velocity {v} {
    switch -- [string tolower [string trim $v]] {
        "" - "." - "-" - "0" { return . }
        s - soft            { return soft }
        m - medium          { return medium }
        h - hard            { return hard }
        default             { return bad }
    }
}

# groove::config ?-option value ...?
#
#   -meter {BEATS UNIT}     4 4 by default
#   -bars N                 1 or 2; 1 by default
#   -resolution N           steps per pulse; 2 by default (8ths in /4)
#   -swing R                0.5 straight, 0.667 triplet, 0.75 hard
#   -pads {{SOUND VOLUME CHOKE} ...}   exactly 6
#   -hits {{V ...} ...}     a row per pad, or the rock beat when empty
#
# The grid is bars * beats * resolution steps. A hits row has one token per
# step; "." is a rest, and soft/medium/hard (or s/m/h) are the velocities.
proc groove::config {args} {
    array set o {
        -meter {4 4} -bars 1 -resolution 2 -swing 0.5 -pads {} -hits {}
    }
    if {[llength $args] % 2} {
        error "expected -option value pairs, got \"$args\""
    }
    foreach {key value} $args {
        if {$key ni {-meter -bars -resolution -swing -pads -hits}} {
            error "bad option \"$key\": must be -meter, -bars, -resolution, -swing, -pads, or -hits"
        }
    }
    array set o $args

    lassign $o(-meter) beats unit
    if {![string is integer -strict $beats] || $beats < 1 || $beats > 16} {
        error "bad meter \"$o(-meter)\": the beats must be 1 to 16"
    }
    if {$unit ni {2 4 8 16}} {
        error "bad meter \"$o(-meter)\": the unit must be 2, 4, 8, or 16"
    }
    if {$o(-bars) ni $::groove::barChoices} {
        error "bad bars \"$o(-bars)\": must be 1 or 2"
    }
    set options [groove::resolutions $o(-meter)]
    if {$o(-resolution) ni $options} {
        error "bad resolution \"$o(-resolution)\" for $beats/$unit: must be one of $options"
    }
    lassign $::groove::swingRange low high
    if {![string is double -strict $o(-swing)] || $o(-swing) < $low || $o(-swing) > $high} {
        error "bad swing \"$o(-swing)\": must be $low to $high"
    }

    if {[llength $o(-pads)] != $::groove::padCount} {
        error "bad -pads: expected $::groove::padCount pads of {SOUND VOLUME ?CHOKE?}, got \"$o(-pads)\""
    }
    set pads {}
    foreach pad $o(-pads) {
        if {[llength $pad] < 2 || [llength $pad] > 3} {
            error "bad pad \"$pad\": expected {SOUND VOLUME ?CHOKE?}"
        }
        lassign $pad sound volume choke
        if {$choke eq ""} { set choke 0 }
        if {![string is double -strict $volume] || $volume < 0 || $volume > 1} {
            error "bad pad volume \"$volume\": must be 0 to 1"
        }
        if {![string is integer -strict $choke] || $choke < 0} {
            error "bad pad choke \"$choke\": must be 0 or more"
        }
        lappend pads [list $sound $volume $choke]
    }
    set o(-pads) $pads

    set steps [expr {$beats * $o(-resolution) * $o(-bars)}]
    if {[llength $o(-hits)] == 0} {
        if {$beats == 4 && $unit == 4 && $o(-bars) == 1 && $o(-resolution) == 2} {
            set o(-hits) [groove::rock]
        } else {
            set o(-hits) [lrepeat $::groove::padCount [lrepeat $steps .]]
        }
    }
    if {[llength $o(-hits)] != $::groove::padCount} {
        error "bad -hits: expected a row for each of $::groove::padCount pads"
    }
    set rows {}
    foreach row $o(-hits) {
        set out {}
        foreach v $row {
            set velocity [groove::velocity $v]
            if {$velocity eq "bad"} {
                error "bad hit \"$v\": must be ., soft, medium, or hard"
            }
            lappend out $velocity
        }
        if {[llength $out] != $steps} {
            error "bad -hits row: expected $steps steps, got [llength $out]"
        }
        lappend rows $out
    }
    set o(-hits) $rows

    return [array get o]
}

# groove::swing R -- ClickPocket's off-step ratio to ztcl's delay: 2*(r-0.5).
proc groove::swing {r} {
    set s [expr {2.0 * ($r - 0.5)}]
    if {$s < 0} { return 0.0 }
    if {$s > 0.5} { return 0.5 }
    return $s
}

# groove::swingFor CONFIG -- 0 when the resolution has nothing to swing.
proc groove::swingFor {cfg} {
    set res [dict get $cfg -resolution]
    if {$res != 2 && $res != 4} { return 0.0 }
    return [groove::swing [dict get $cfg -swing]]
}

# groove::num V -- a gain as a ztcl step: a rest at 0, else a decimal.
proc groove::num {v} {
    if {$v <= 0} { return . }
    if {$v >= 1} { return 1.0 }
    return [format %.4f $v]
}

# groove::padTracks CONFIG -- one `{SOUND ?-choke GROUP? ?-gain VOLUME} STEPS`
# pair for each pad, as a list of six tracks. A step is `.` or a velocity gain.
proc groove::padTracks {cfg} {
    lassign [dict get $cfg -meter] beats unit
    set res [dict get $cfg -resolution]
    set bars [dict get $cfg -bars]
    set steps [expr {$beats * $res * $bars}]
    set pads [dict get $cfg -pads]
    set hits [dict get $cfg -hits]

    set tracks {}
    foreach pad $pads row $hits {
        lassign $pad sound volume choke
        set out {}
        for {set step 0} {$step < $steps} {incr step} {
            set v [lindex $row $step]
            if {$v eq "."} {
                lappend out .
            } else {
                lappend out [groove::num [dict get $::groove::velocityGain $v]]
            }
        }
        set spec [list $sound]
        if {$choke > 0} { lappend spec -choke $choke }
        lappend spec -gain $volume
        lappend tracks [list $spec $out]
    }
    return $tracks
}

# groove::tracks CONFIG -- the TRACKS list of `ztcl::audio pattern`: the same
# six tracks, flattened, one SOUND ... STEPS entry after another.
proc groove::tracks {cfg} {
    return [concat {*}[groove::padTracks $cfg]]
}

# ---------------------------------------------------------------- editing
#
# These mirror Groove.swift's `// MARK: Editing` methods. A groove config is a
# plain dict, so each takes one and returns a new one instead of mutating it:
#
#   set cfg [groove::cycle $cfg $pad $step]
#
# A cell is `.` (empty) or a velocity (soft, medium, hard). The grid is
# `-hits`: one row per pad, one token per step.

# groove::stepsPerBar CONFIG -- the columns of one bar: meter.beats * resolution.
proc groove::stepsPerBar {cfg} {
    lassign [dict get $cfg -meter] beats unit
    return [expr {$beats * [dict get $cfg -resolution]}]
}

# groove::stepCount CONFIG -- the columns of the whole cycle, all bars.
proc groove::stepCount {cfg} {
    return [expr {[groove::stepsPerBar $cfg] * [dict get $cfg -bars]}]
}

# groove::swings CONFIG -- whether the grid's steps can swing. Only 2 and 4
# steps per pulse do; triplets and single pulses do not.
proc groove::swings {cfg} {
    set res [dict get $cfg -resolution]
    return [expr {$res == 2 || $res == 4}]
}

# groove::resolutionLabel STEPS METER -- Groove.resolutionLabel: "8ths" etc.
proc groove::resolutionLabel {steps meter} {
    if {$steps == 3} { return Triplets }
    lassign $meter beats unit
    switch -- [expr {$unit * $steps}] {
        4       { return Quarters }
        8       { return 8ths }
        16      { return 16ths }
        default { return 32nds }
    }
}

# groove::velocityIndex V -- Velocity.rawValue, which ranks the velocities:
# soft 1, medium 2, hard 3, and an empty cell 0. The grid keeps the higher
# of two hits that land together.
proc groove::velocityIndex {v} {
    switch -- [groove::velocity $v] {
        soft   { return 1 }
        medium { return 2 }
        hard   { return 3 }
        default { return 0 }
    }
}

# groove::after V -- Velocity.after: tapping a step goes empty → hard →
# medium → soft → empty.
proc groove::after {v} {
    switch -- [groove::velocity $v] {
        .      { return hard }
        hard   { return medium }
        medium { return soft }
        soft   { return . }
        default { error "bad hit \"$v\": must be ., soft, medium, or hard" }
    }
}

# groove::hit CONFIG PAD STEP -- the velocity at a cell, or "." when empty.
proc groove::hit {cfg pad step} {
    set rows [dict get $cfg -hits]
    if {$pad < 0 || $pad >= [llength $rows]} { return . }
    set row [lindex $rows $pad]
    if {$step < 0 || $step >= [llength $row]} { return . }
    return [lindex $row $step]
}

# groove::setHit CONFIG PAD STEP V -- the grid with one cell set to V. A
# velocity token or "." is accepted; an unknown one is an error. A cell
# outside the grid leaves the config unchanged.
proc groove::setHit {cfg pad step v} {
    set rows [dict get $cfg -hits]
    if {$pad < 0 || $pad >= [llength $rows]} { return $cfg }
    set row [lindex $rows $pad]
    if {$step < 0 || $step >= [llength $row]} { return $cfg }
    set velocity [groove::velocity $v]
    if {$velocity eq "bad"} {
        error "bad hit \"$v\": must be ., soft, medium, or hard"
    }
    lset row $step $velocity
    lset rows $pad $row
    return [dict set cfg -hits $rows]
}

# groove::cycle CONFIG PAD STEP -- the grid after one tap of a step.
proc groove::cycle {cfg pad step} {
    set v [groove::hit $cfg $pad $step]
    return [groove::setHit $cfg $pad $step [groove::after $v]]
}

# groove::clearRow CONFIG PAD -- the pad's row emptied.
proc groove::clearRow {cfg pad} {
    set rows [dict get $cfg -hits]
    if {$pad < 0 || $pad >= [llength $rows]} { return $cfg }
    lset rows $pad [lrepeat [groove::stepCount $cfg] .]
    return [dict set cfg -hits $rows]
}

# groove::pad CONFIG PAD -- the {SOUND VOLUME CHOKE} of one pad, or "" when
# the pad is outside the six.
proc groove::pad {cfg pad} {
    set pads [dict get $cfg -pads]
    if {$pad < 0 || $pad >= [llength $pads]} { return "" }
    return [lindex $pads $pad]
}

# groove::setPadVolume CONFIG PAD VOLUME -- one pad's volume (0 to 1). The
# sound and the choke group stay; an out-of-range volume or a pad outside the
# six leaves the config unchanged.
proc groove::setPadVolume {cfg pad volume} {
    set pads [dict get $cfg -pads]
    if {$pad < 0 || $pad >= [llength $pads]} { return $cfg }
    if {![string is double -strict $volume] || $volume < 0 || $volume > 1} {
        return $cfg
    }
    lassign [lindex $pads $pad] sound old choke
    lset pads $pad [list $sound $volume $choke]
    return [dict set cfg -pads $pads]
}

# groove::setPadSound CONFIG PAD SOUND ?CHOKE? -- one pad's sound and choke
# group, with its volume kept.
proc groove::setPadSound {cfg pad sound {choke 0}} {
    set pads [dict get $cfg -pads]
    if {$pad < 0 || $pad >= [llength $pads]} { return $cfg }
    if {$sound eq ""} { return $cfg }
    if {![string is integer -strict $choke] || $choke < 0 || $choke > 65535} {
        return $cfg
    }
    lset pads $pad [list $sound [lindex [lindex $pads $pad] 1] $choke]
    return [dict set cfg -pads $pads]
}

# groove::setSwing CONFIG R -- a swing ratio in BasicClick.swingRange.
proc groove::setSwing {cfg r} {
    lassign $::groove::swingRange low high
    if {![string is double -strict $r] || $r < $low || $r > $high} { return $cfg }
    dict set cfg -swing $r
    return $cfg
}

# groove::setBars CONFIG N -- Groove.setBars: going to 2 bars repeats bar 1;
# going back to 1 keeps bar 1.
proc groove::setBars {cfg newBars} {
    if {$newBars eq [dict get $cfg -bars]} { return $cfg }
    if {$newBars ni $::groove::barChoices} { return $cfg }
    set perBar [groove::stepsPerBar $cfg]
    set moved {}
    foreach row [dict get $cfg -hits] {
        set out {}
        for {set i 0} {$i < $perBar * $newBars} {incr i} {
            lappend out [lindex $row [expr {$i % $perBar}]]
        }
        lappend moved $out
    }
    dict set cfg -bars $newBars
    dict set cfg -hits $moved
    return $cfg
}

# groove::setResolution CONFIG N -- Groove.setResolution: every hit moves to
# the nearest step of the new grid, and two landing together keep the harder.
proc groove::setResolution {cfg newRes} {
    set oldRes [dict get $cfg -resolution]
    if {$newRes eq $oldRes} { return $cfg }
    if {$newRes ni [groove::resolutions [dict get $cfg -meter]]} { return $cfg }
    lassign [dict get $cfg -meter] beats unit
    set bars [dict get $cfg -bars]
    set count [expr {$beats * $newRes * $bars}]
    set moved {}
    foreach row [dict get $cfg -hits] {
        set out [lrepeat $count .]
        set step 0
        foreach v $row {
            if {$v ne "."} {
                set to [expr {int(round(double($step) / $oldRes * $newRes)) % $count}]
                if {[groove::velocityIndex $v] > [groove::velocityIndex [lindex $out $to]]} {
                    lset out $to $v
                }
            }
            incr step
        }
        lappend moved $out
    }
    dict set cfg -resolution $newRes
    dict set cfg -hits $moved
    return $cfg
}

# groove::setMeter CONFIG METER -- Groove.setMeter: hits keep their bar and
# pulse, ones past the new bar's end are dropped, and a resolution the new
# meter does not offer becomes the nearest one it does.
proc groove::setMeter {cfg newMeter} {
    if {$newMeter eq [dict get $cfg -meter]} { return $cfg }
    lassign $newMeter newBeats newUnit
    lassign [dict get $cfg -meter] beats unit
    set oldRes [dict get $cfg -resolution]
    set bars [dict get $cfg -bars]
    set oldPerBar [expr {$beats * $oldRes}]
    set newPerBar [expr {$newBeats * $oldRes}]

    set moved {}
    foreach row [dict get $cfg -hits] {
        set out {}
        for {set i 0} {$i < $newPerBar * $bars} {incr i} {
            set bar [expr {$i / $newPerBar}]
            set s [expr {$i % $newPerBar}]
            if {$s < $oldPerBar} {
                lappend out [lindex $row [expr {$bar * $oldPerBar + $s}]]
            } else {
                lappend out .
            }
        }
        lappend moved $out
    }

    # The resolution the meter offers nearest the current one, the first on a
    # tie -- Swift's `min { abs($0 - stepsPerPulse) < abs($1 - stepsPerPulse) }`.
    set chosen [lindex [groove::resolutions $newMeter] 0]
    set best [expr {abs($chosen - $oldRes)}]
    foreach opt [groove::resolutions $newMeter] {
        set d [expr {abs($opt - $oldRes)}]
        if {$d < $best} { set best $d; set chosen $opt }
    }

    dict set cfg -meter $newMeter
    dict set cfg -hits $moved
    return [groove::setResolution $cfg $chosen]
}

# groove::stepWithin STEP STEPS SWING -- Steps.offset: where a step falls
# inside its pulse, as a fraction of the pulse. SWING is ClickPocket's ratio
# (0.5 straight, 0.667 triplet, 0.75 hard), not ztcl's delay.
proc groove::stepWithin {step steps swing} {
    switch -- $steps {
        2 { return [expr {$step == 0 ? 0.0 : $swing}] }
        4 {
            set table [list 0.0 [expr {$swing * 0.5}] 0.5 [expr {0.5 + $swing * 0.5}]]
            return [lindex $table $step]
        }
        default { return [expr {double($step) / $steps}] }
    }
}

# groove::stepOffset CONFIG STEP -- Groove.offset(ofStep:): where a step
# falls, in pulses from the start of the cycle, swing included.
proc groove::stepOffset {cfg step} {
    set res [dict get $cfg -resolution]
    set pulse [expr {$step / $res}]
    set within [expr {$step % $res}]
    set swing [expr {[groove::swings $cfg] ? [dict get $cfg -swing] : 0.5}]
    return [expr {$pulse + [groove::stepWithin $within $res $swing]}]
}

# groove::nearestStep CONFIG PULSE -- Groove.nearestStep(to:): the step
# nearest a pulse, and how far ahead of it that step is (negative when
# behind). The grid wraps, so a hit just past the end lands on step 0.
proc groove::nearestStep {cfg pulse} {
    lassign [dict get $cfg -meter] beats unit
    set half [expr {double($beats * [dict get $cfg -bars]) / 2.0}]
    set count [groove::stepCount $cfg]
    set bestStep 0
    set bestAhead 0.0
    for {set step 0} {$step < $count} {incr step} {
        set d [expr {[groove::stepOffset $cfg $step] - $pulse}]
        if {$d > $half} { set d [expr {$d - 2 * $half}] }
        if {$d < -$half} { set d [expr {$d + 2 * $half}] }
        if {$step == 0 || abs($d) < abs($bestAhead)} {
            set bestStep $step
            set bestAhead $d
        }
    }
    return [list $bestStep $bestAhead]
}

# groove::stepAt CONFIG PULSE -- the step of the bar playing at PULSE (pulses
# from the bar's start), clamped to the bar. What the step grid outlines.
proc groove::stepAt {cfg pulse} {
    set res [dict get $cfg -resolution]
    lassign [dict get $cfg -meter] beats unit
    set perBar [expr {$beats * $res}]
    set step [expr {int($pulse * $res)}]
    if {$step < 0} { return 0 }
    if {$step >= $perBar} { return [expr {$perBar - 1}] }
    return $step
}

# groove::play CONFIG ?-tempo BPM? ?-loop BARS? ?-countin BARS?
#                      ?-in MS? ?-at FRAME? ?-command SCRIPT?
#
# Starts the pattern and gives its id, as `ztcl::audio pattern` does.
proc groove::play {cfg args} {
    array set o {
        -tempo 120 -loop 0 -countin 0 -in 0 -at {} -command {}
    }
    if {[llength $args] % 2} {
        error "expected -option value pairs, got \"$args\""
    }
    foreach {key value} $args {
        if {$key ni {-tempo -loop -countin -in -at -command}} {
            error "bad option \"$key\": must be -tempo, -loop, -countin, -in, -at, or -command"
        }
    }
    array set o $args

    lassign [dict get $cfg -meter] beats unit
    set opts [list -tempo $o(-tempo) -meter "$beats/$unit" \
        -subdivision [dict get $cfg -resolution]]

    set swing [groove::swingFor $cfg]
    if {$swing > 0} { lappend opts -swing $swing }
    if {$o(-loop) > 0} { lappend opts -loop $o(-loop) }
    if {$o(-countin) > 0} { lappend opts -countin $o(-countin) }
    if {$o(-command) ne ""} { lappend opts -command $o(-command) }
    if {$o(-at) ne ""} {
        lappend opts -at $o(-at)
    } else {
        lappend opts -in $o(-in)
    }

    return [ztcl::audio pattern [groove::tracks $cfg] {*}$opts]
}
