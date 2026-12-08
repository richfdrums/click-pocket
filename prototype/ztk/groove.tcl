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
