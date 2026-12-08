# screen.tcl -- ClickPocket's ztk screen: the click, and the groove step grid.
#
#   ztk --allow audio,event,file,channels prototype/ztk/screen.tcl
#
# The screen toggles between Click (the beat numeral) and Groove (a six-pad
# step grid). The numeral and the playhead read `ztcl::audio position -heard`,
# and the grid edits a groove config through the pure functions in groove.tcl,
# so a step tap is the same `groove::cycle` the editing tests cover.
#
# A headless smoke test, with no sound card:
#
#   ztk --headless --allow audio,event,file,channels prototype/ztk/screen.tcl test

set here [file dirname [info script]]
source [file join $here click.tcl]
source [file join $here groove.tcl]

interp alias {} game {} ztk::game

namespace eval scr {}

# ---------------------------------------------------------------- state

set ::bpm 120
set ::mode click
set ::pattern ""
set ::isPlaying 0
set ::live 0
set ::shownBar 1

set ::lastBar 0
set ::lastBeat 0
set ::lastStep 0

# A groove pattern that is started or restarted records a cycle origin and the
# frames per pulse at that tempo. Editing while playing can then restart on the
# next bar without drifting.
set ::grooveOrigin 0
set ::grooveFpm 1.0

# ---------------------------------------------------------------- geometry

set ::W 360
set ::H 640
set ::margin 10
set ::labelW 34
set ::rowH 30
set ::rowGap 4
set ::gridTop 96
set ::gx [expr {$::margin + $::labelW}]
set ::gw [expr {$::W - 2 * $::margin - $::labelW}]

set ::padColors {#ff6b6b #ffd166 #7ad7ff #a8e6a1 #c792ea #ff9f68}
set ::padLabels {K S H Sh Cb Co}

# ---------------------------------------------------------------- audio

if {[catch {ztcl::audio configure -device default} err]} {
    ztcl::audio configure -device offline -rate 48000
    set ::audioNote "no live audio"
} else {
    set ::live 1
    set ::audioNote ""
}

set accent [ztcl::audio load -wave sine -freq 1500 -length 30 -decay 25 -sustain 0]
set beat   [ztcl::audio load -wave sine -freq 1000 -length 30 -decay 25 -sustain 0]
set sub    [ztcl::audio load -wave noise -length 20 -decay 15 -sustain 0]
set ::clickCfg [click::config -meter {4 4} -subdivision 2 -swing 0.5 \
    -accent [list $accent 1.0] -beat [list $beat 0.8] -sub [list $sub 0.6]]

set kick    [ztcl::audio load -wave sine -freq 60 -length 120 -decay 110 -sustain 0]
set snare   [ztcl::audio load -wave noise -length 90 -decay 80 -sustain 0]
set hat     [ztcl::audio load -wave noise -length 30 -decay 25 -sustain 0]
set shaker  [ztcl::audio load -wave noise -length 40 -decay 35 -sustain 0]
set cowbell [ztcl::audio load -wave square -freq 800 -length 90 -decay 80 -sustain 0]
set conga   [ztcl::audio load -wave sine -freq 300 -length 90 -decay 80 -sustain 0]
set ::pads [list \
    [list $kick 1.0 0] \
    [list $snare 0.9 0] \
    [list $hat 0.7 1] \
    [list $shaker 0.6 0] \
    [list $cowbell 0.6 0] \
    [list $conga 0.8 0]]
set ::grooveCfg [groove::config -pads $::pads]

# ---------------------------------------------------------------- canvas

proc scr::blend {a b frac} {
    scan $a "#%2x%2x%2x" ar ag ab
    scan $b "#%2x%2x%2x" br bg bb
    set r [expr {int($ar * $frac + $br * (1 - $frac))}]
    set g [expr {int($ag * $frac + $bg * (1 - $frac))}]
    set bl [expr {int($ab * $frac + $bb * (1 - $frac))}]
    return [format "#%02x%02x%02x" $r $g $bl]
}

proc scr::cellFill {v beatStart pad} {
    if {$v eq "."} {
        return [expr {$beatStart ? "#243244" : "#1a2633"}]
    }
    set color [lindex $::padColors $pad]
    switch -- $v {
        hard   { return $color }
        medium { return [scr::blend $color "#101820" 0.55] }
        soft   { return [scr::blend $color "#101820" 0.30] }
        default { return $color }
    }
}

proc scr::build {} {
    wm title . "ClickPocket"
    . configure -background #101820
    canvas .c -width $::W -height $::H -background #101820 -highlightthickness 0
    pack .c
    game view . -fit letterbox

    .c create text 180 18 -text "ClickPocket" -fill #8a93a6 -font {Helvetica 15} -tags shared

    # Click / Groove toggle.
    .c create rectangle 96 34 178 68 -fill #ffe27a -outline "" -tags {segclickbg shared}
    .c create text 137 51 -text "Click" -fill #101820 -font {Helvetica 15 bold} -tags {segclicktext shared}
    .c create rectangle 182 34 264 68 -fill #1b2433 -outline "" -tags {seggroovebg shared}
    .c create text 223 51 -text "Groove" -fill #8a93a6 -font {Helvetica 15 bold} -tags {seggroovetext shared}
    foreach tag {segclickbg segclicktext} { .c bind $tag <Button-1> {setMode click} }
    foreach tag {seggroovebg seggroovetext} { .c bind $tag <Button-1> {setMode groove} }

    # Click view: the beat numeral.
    .c create oval 80 100 280 300 -fill #182130 -outline #2b3648 -width 2 -tags clickview
    .c create text 180 200 -text "—" -fill #ffe27a -font {Helvetica 96 bold} -tags {beat clickview}
    .c create text 180 326 -text "" -fill #ffffff -font {Helvetica 18} -tags {clickpos clickview}
    .c create text 180 352 -text "" -fill #8a93a6 -font {Helvetica 13} -tags {clickmeter clickview}

    # Groove view: pad labels, then cells drawn by drawGrid.
    for {set i 0} {$i < 6} {incr i} {
        set y [expr {$::gridTop + $i * ($::rowH + $::rowGap) + $::rowH / 2}]
        .c create text [expr {$::margin + $::labelW / 2}] $y -text [lindex $::padLabels $i] \
            -fill #8a93a6 -font {Helvetica 11 bold} -tags {padlabel grooveview}
    }

    # Groove view: meter, resolution, and bars buttons.
    .c create rectangle 20 312 100 344 -fill #1b2433 -outline "" -tags {meterbg grooveview}
    .c create text 60 328 -text "" -fill #ffffff -font {Helvetica 13 bold} -tags {metertext grooveview}
    .c create rectangle 110 312 220 344 -fill #1b2433 -outline "" -tags {resbg grooveview}
    .c create text 165 328 -text "" -fill #ffffff -font {Helvetica 13 bold} -tags {restext grooveview}
    .c create rectangle 230 312 340 344 -fill #1b2433 -outline "" -tags {barsbg grooveview}
    .c create text 285 328 -text "" -fill #ffffff -font {Helvetica 13 bold} -tags {barstext grooveview}
    foreach tag {meterbg metertext} { .c bind $tag <Button-1> scr::cycleMeter }
    foreach tag {resbg restext} { .c bind $tag <Button-1> scr::cycleResolution }
    foreach tag {barsbg barstext} { .c bind $tag <Button-1> scr::clickBars }

    # Transport: tempo, Tap, Start/Stop, status.
    .c create rectangle 40 368 90 408 -fill #1b2433 -outline "" -tags {minusbg shared}
    .c create text 65 388 -text "−" -fill #ffffff -font {Helvetica 20 bold} -tags {minustext shared}
    .c create text 180 384 -text "" -fill #ffe27a -font {Helvetica 26 bold} -tags {tempotext shared}
    .c create text 180 406 -text "BPM" -fill #8a93a6 -font {Helvetica 10} -tags {bpmlabel shared}
    .c create rectangle 270 368 320 408 -fill #1b2433 -outline "" -tags {plusbg shared}
    .c create text 295 388 -text "+" -fill #ffffff -font {Helvetica 20 bold} -tags {plustext shared}
    .c bind minusbg {nudgeTempo -1}
    .c bind minustext {nudgeTempo -1}
    .c bind plusbg {nudgeTempo 1}
    .c bind plustext {nudgeTempo 1}

    .c create rectangle 40 440 150 486 -fill #1b2433 -outline "" -tags {tapbg shared}
    .c create text 95 463 -text "Tap" -fill #ffffff -font {Helvetica 16 bold} -tags {taptext shared}
    .c bind tapbg scr::tap
    .c bind taptext scr::tap

    .c create rectangle 210 440 320 486 -fill #ffe27a -outline "" -tags {startbg shared}
    .c create text 265 463 -text "Start" -fill #101820 -font {Helvetica 16 bold} -tags {starttext shared}
    .c bind startbg toggle
    .c bind starttext toggle

    .c create text 180 516 -text $::audioNote -fill #7ad7ff -font {Helvetica 12} -tags {status shared}

    # The groove playhead, hidden until a groove plays.
    .c create rectangle 0 0 0 0 -outline #ffe27a -width 2 -fill "" -state hidden -tags playhead
}

proc scr::drawGrid {} {
    .c delete cell
    set res [dict get $::grooveCfg -resolution]
    lassign [dict get $::grooveCfg -meter] beats unit
    set perBar [expr {$beats * $res}]
    set base [expr {($::shownBar - 1) * $perBar}]
    set cell [expr {double($::gw) / $perBar}]
    set ::cell $cell

    for {set pad 0} {$pad < 6} {incr pad} {
        for {set col 0} {$col < $perBar} {incr col} {
            set step [expr {$base + $col}]
            set v [groove::hit $::grooveCfg $pad $step]
            set x0 [expr {$::gx + $col * $cell + 1.5}]
            set y0 [expr {$::gridTop + $pad * ($::rowH + $::rowGap) + 1.5}]
            set w [expr {$cell - 3}]
            set h [expr {$::rowH - 3}]
            set fill [scr::cellFill $v [expr {$col % $res == 0}] $pad]
            set id [.c create rectangle $x0 $y0 [expr {$x0 + $w}] [expr {$y0 + $h}] \
                -fill $fill -outline "" -tags {cell grooveview}]
            .c bind $id <Button-1> [list tapCell $pad $step]
        }
    }
    .c itemconfigure grooveview -state [expr {$::mode eq "groove" ? "normal" : "hidden"}]
    .c raise playhead
}

proc scr::updateReadouts {} {
    .c itemconfigure tempotext -text $::bpm
    lassign [dict get $::grooveCfg -meter] beats unit
    .c itemconfigure metertext -text "$beats/$unit"
    .c itemconfigure restext -text [groove::resolutionLabel \
        [dict get $::grooveCfg -resolution] [dict get $::grooveCfg -meter]]
    set bars [dict get $::grooveCfg -bars]
    .c itemconfigure barstext -text [expr {$bars == 1 ? "1 bar" : "Bar $::shownBar/2"}]
}

proc scr::applyMode {} {
    if {$::mode eq "groove"} {
        .c itemconfigure clickview -state hidden
        .c itemconfigure grooveview -state normal
        .c itemconfigure segclickbg -fill "#1b2433"
        .c itemconfigure segclicktext -fill "#8a93a6"
        .c itemconfigure seggroovebg -fill "#ffe27a"
        .c itemconfigure seggroovetext -fill "#101820"
    } else {
        .c itemconfigure grooveview -state hidden
        .c itemconfigure clickview -state normal
        .c itemconfigure segclickbg -fill "#ffe27a"
        .c itemconfigure segclicktext -fill "#101820"
        .c itemconfigure seggroovebg -fill "#1b2433"
        .c itemconfigure seggroovetext -fill "#8a93a6"
        .c itemconfigure playhead -state hidden
    }
}

# ---------------------------------------------------------------- editing

proc setMode {m} {
    if {$m eq $::mode} { return }
    if {$::isPlaying} { stopPlaying }
    set ::mode $m
    scr::applyMode
    scr::updateReadouts
    if {$m eq "click"} { setStatus "" }
}

proc tapCell {pad step} {
    if {$::mode ne "groove"} { return }
    set new [groove::cycle $::grooveCfg $pad $step]
    if {$new eq $::grooveCfg} { return }
    applyGrooveChange $new
}

proc applyGrooveChange {newcfg} {
    if {$newcfg eq $::grooveCfg} { return }
    set ::grooveCfg $newcfg
    if {$::shownBar > [dict get $::grooveCfg -bars]} { set ::shownBar 1 }
    scr::drawGrid
    scr::updateReadouts
    if {$::isPlaying && $::mode eq "groove"} { scr::restartAtNextBar }
}

proc scr::cycleResolution {} {
    if {$::mode ne "groove"} { return }
    set options [groove::resolutions [dict get $::grooveCfg -meter]]
    set cur [dict get $::grooveCfg -resolution]
    set i [lsearch -exact $options $cur]
    set next [lindex $options [expr {($i + 1) % [llength $options]}]]
    applyGrooveChange [groove::setResolution $::grooveCfg $next]
}

proc scr::cycleMeter {} {
    if {$::mode ne "groove"} { return }
    set meters {{4 4} {3 4} {5 4} {5 8} {6 8} {7 8} {12 8}}
    set cur [dict get $::grooveCfg -meter]
    set i [lsearch -exact $meters $cur]
    set next [lindex $meters [expr {($i + 1) % [llength $meters]}]]
    applyGrooveChange [groove::setMeter $::grooveCfg $next]
}

proc scr::clickBars {} {
    if {$::mode ne "groove"} { return }
    set bars [dict get $::grooveCfg -bars]
    if {$bars == 1} {
        set ::shownBar 1
        applyGrooveChange [groove::setBars $::grooveCfg 2]
    } elseif {$::shownBar == 1} {
        set ::shownBar 2
        scr::drawGrid
        scr::updateReadouts
    } else {
        set ::shownBar 1
        applyGrooveChange [groove::setBars $::grooveCfg 1]
    }
}

# ---------------------------------------------------------------- transport

proc scr::framesPerPulse {} {
    return [expr {60.0 * [ztcl::audio cget -rate] / $::bpm}]
}

# The pulse position of the present frame, from the last cycle origin. It
# survives tempo changes because the origin is moved when the tempo changes.
proc scr::phase {} {
    if {$::grooveFpm <= 0} { return 0.0 }
    set frame [dict get [ztcl::audio position] frame]
    return [expr {($frame - $::grooveOrigin) / $::grooveFpm}]
}

proc startPlaying {} {
    if {!$::live} {
        setStatus "Start needs an audio output"
        return
    }
    if {$::mode eq "click"} {
        set ::pattern [click::play $::clickCfg -tempo $::bpm]
        set ::grooveOrigin 0
    } else {
        set frame [dict get [ztcl::audio position] frame]
        set ::grooveFpm [scr::framesPerPulse]
        set ::pattern [groove::play $::grooveCfg -tempo $::bpm -in 0]
        set ::grooveOrigin $frame
    }
    set ::isPlaying 1
    .c itemconfigure starttext -text "Stop"
    setStatus "playing"
}

proc stopPlaying {} {
    if {$::pattern ne ""} { ztcl::audio stop $::pattern }
    set ::pattern ""
    set ::isPlaying 0
    .c itemconfigure beat -text "—"
    .c itemconfigure clickpos -text ""
    .c itemconfigure playhead -state hidden
    .c itemconfigure starttext -text "Start"
    setStatus "stopped"
}

proc toggle {} {
    if {$::isPlaying} { stopPlaying } else { startPlaying }
}

# Apply a groove edit while it plays, on the next bar so the beat stays even.
proc scr::restartAtNextBar {} {
    if {$::pattern ne ""} { ztcl::audio stop $::pattern }
    lassign [dict get $::grooveCfg -meter] beats unit
    set into [expr {fmod([scr::phase], $beats)}]
    if {$into < 0} { set into [expr {$into + $beats}] }
    set frame [dict get [ztcl::audio position] frame]
    set next [expr {int($frame + ($beats - $into) * $::grooveFpm)}]
    set ::pattern [groove::play $::grooveCfg -tempo $::bpm -at $next]
    set ::grooveOrigin $next
    set ::isPlaying 1
}

proc nudgeTempo {delta} {
    set new [expr {$::bpm + $delta}]
    if {$new < 20} { set new 20 }
    if {$new > 300} { set new 300 }
    if {$new == $::bpm} { return }
    set oldPhase [expr {$::isPlaying && $::mode eq "groove" ? [scr::phase] : 0}]
    set frame [expr {$::isPlaying ? [dict get [ztcl::audio position] frame] : 0}]
    set ::bpm $new
    if {$::isPlaying && $::mode eq "groove"} {
        set ::grooveFpm [scr::framesPerPulse]
        set ::grooveOrigin [expr {$frame - $oldPhase * $::grooveFpm}]
    }
    if {$::isPlaying && $::pattern ne ""} {
        catch {ztcl::audio tempo $::pattern $::bpm -bar 1}
    }
    scr::updateReadouts
}

proc scr::tap {} {
    set now [clock milliseconds]
    lappend ::taps $now
    if {[llength $::taps] > 5} { set ::taps [lrange $::taps end-4 end] }
    set m [llength $::taps]
    if {$m < 2} { return }
    set intervals {}
    for {set i 1} {$i < $m} {incr i} {
        lappend intervals [expr {[lindex $::taps $i] - [lindex $::taps $i-1]}]
    }
    set sum 0
    foreach d $intervals { incr sum $d }
    set avg [expr {double($sum) / [llength $intervals]}]
    if {$avg <= 0} { return }
    set tapped [expr {int(round(60000.0 / $avg))}]
    if {$tapped >= 20 && $tapped <= 300} { nudgeTempo [expr {$tapped - $::bpm}] }
}

proc setStatus {text} {
    .c itemconfigure status -text $text
}

# ---------------------------------------------------------------- the loop

proc scr::showPlayhead {col} {
    if {![info exists ::cell] || $::cell <= 0} { return }
    set x0 [expr {$::gx + $col * $::cell}]
    set y0 $::gridTop
    set y1 [expr {$y0 + 6 * ($::rowH + $::rowGap)}]
    .c coords playhead $x0 $y0 [expr {$x0 + $::cell}] $y1
    .c itemconfigure playhead -state normal
    .c raise playhead
}

proc draw {frac} {
    if {!$::isPlaying || $::pattern eq ""} { return }
    if {[catch {ztcl::audio position -heard $::pattern} at]} { return }
    set bar [dict get $at bar]
    set beat [dict get $at beat]
    set step [dict get $at step]
    set muted [dict get $at muted]
    set ::lastBar $bar
    set ::lastBeat $beat
    set ::lastStep $step

    if {$::mode eq "click"} {
        .c itemconfigure beat -text $beat
        .c itemconfigure clickpos -text "bar $bar · beat $beat"
        return
    }

    lassign [dict get $::grooveCfg -meter] beats unit
    set bars [dict get $::grooveCfg -bars]
    set barIdx [expr {(($bar - 1) % $bars + $bars) % $bars + 1}]
    if {$muted || $barIdx != $::shownBar} {
        .c itemconfigure playhead -state hidden
    } else {
        scr::showPlayhead [expr {$step - 1}]
    }
}

# ---------------------------------------------------------------- start

scr::build
setMode click
scr::drawGrid
scr::updateReadouts
if {[lindex $argv 0] eq "groove"} { setMode groove }
game loop -draw draw

# ---------------------------------------------------------------- smoke test

if {[lindex $argv 0] eq "test"} {
    set ::checkpass 0
    set ::checkfail 0
    proc t {cond msg} {
        if {$cond} {
            incr ::checkpass
            puts "ok   $msg"
        } else {
            incr ::checkfail
            puts "FAIL $msg"
        }
    }

    if {$::isPlaying} { stopPlaying }
    ztcl::audio configure -device offline -rate 48000
    set ::live 1

    # Click: bar 2, beat 1 after 2.1 s at 120 BPM.
    setMode click
    startPlaying
    ztcl::audio render 2100
    update
    draw 0
    t [expr {$::lastBar == 2 && $::lastBeat >= 1 && $::lastBeat <= 4}] \
        "click shows bar $::lastBar beat $::lastBeat"
    stopPlaying

    # Groove: a tap cycles the cell, and the grid reads it back.
    setMode groove
    set pad 3
    set before [groove::hit $::grooveCfg $pad 0]
    tapCell $pad 0
    t [expr {[groove::hit $::grooveCfg $pad 0] eq [groove::after $before]}] \
        "a step tap cycles its velocity"

    # Resolution and meter changes keep the grid consistent.
    set was [dict get $::grooveCfg -resolution]
    scr::cycleResolution
    t [expr {[dict get $::grooveCfg -resolution] != $was}] \
        "the resolution button changes the grid"
    t [expr {[llength [dict get $::grooveCfg -hits]] == 6}] \
        "the grid keeps six rows"

    # Tempo editing.
    set was $::bpm
    nudgeTempo 10
    t [expr {$::bpm == $was + 10}] "the tempo buttons nudge BPM"

    # Start the groove and read the playhead from the heard clock.
    setMode groove
    startPlaying
    ztcl::audio render 1300
    update
    draw 0
    set perBar [groove::stepsPerBar $::grooveCfg]
    t [expr {$::isPlaying && $::lastStep >= 1 && $::lastStep <= $perBar}] \
        "the groove plays and the playhead reads step $::lastStep of $perBar"
    t [expr {$::lastBar == 1}] "the first bar is playing"

    # Editing while playing keeps playing, on the next bar.
    set old $::pattern
    tapCell 0 0
    t [expr {$::isPlaying && $::pattern ne "" && $::pattern ne $old}] \
        "an edit while playing restarts on the next bar"
    ztcl::audio render 1000
    update
    draw 0
    t [expr {[catch {ztcl::audio position -heard $::pattern}] == 0}] \
        "the restarted groove reports a position"

    # Switching modes stops playback.
    setMode click
    t [expr {!$::isPlaying}] "switching to Click stops playback"

    puts "\n[expr {${::checkpass} + ${::checkfail}}] checks, ${::checkfail} failed"
    if {$::checkfail} { exit 1 }
    exit 0
}
