# screen.tcl -- ClickPocket's ztk screen: the click, and the groove step grid.
#
#   ztk --allow audio,event,file,channels prototype/ztk/screen.tcl
#   ztk --allow audio,event,file,channels prototype/ztk/screen.tcl groove
#
# Two surfaces share one canvas. Click is the beat numeral, a dot for each
# pulse (tap one to cycle accent -> normal -> ghost -> mute), the meter and
# subdivision, and swing. Groove is the six-pad step grid: tap a step to cycle
# empty -> hard -> medium -> soft -> empty, tap a pad's name to choose the pad,
# then change its sound or volume, and use the meter, resolution, and bars
# buttons to reshape the grid.
#
# Every edit goes through the pure functions in click.tcl and groove.tcl, and
# while a pattern plays:
#
#   - a same-shape edit (a step, a level, a pad sound or volume, swing) goes to
#     the running pattern with `ztcl::audio configure -tracks` (the next step)
#     or `-swing` (the next bar), so it swaps live;
#   - a grid-shape edit (meter, resolution, bars) restarts on the next bar,
#     because a live track must keep its step count.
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
set ::selectedPad 0

# What the running pattern is, so an edit knows whether it can swap live.
set ::playingKind ""
set ::playingSteps 0

set ::lastBar 0
set ::lastBeat 0
set ::lastStep 0
set ::lastPulse -1

# The cycle origin and frames per pulse of the running pattern, for the
# next-bar restart of a grid-shape edit. A tempo change moves the origin, so
# the phase stays right.
set ::origin 0
set ::fpm 1.0

# ---------------------------------------------------------------- geometry

set ::W 360
set ::H 640
set ::margin 10
set ::labelW 34
set ::rowH 26
set ::rowGap 3
set ::gridTop 76
set ::gx 44
set ::gw [expr {$::W - $::gx - $::margin}]

set ::padColors {#ff6b6b #ffd166 #7ad7ff #a8e6a1 #c792ea #ff9f68}

# ---------------------------------------------------------------- audio

if {[catch {ztcl::audio configure -device default} err]} {
    ztcl::audio configure -device offline -rate 48000
    set ::audioNote "no live audio"
} else {
    set ::live 1
    set ::audioNote ""
}

# The audio session of iOS (ztcl#1141): a call or an alarm, a lost output
# (headphones out), and the lock screen come to the engine's -command. As the
# Swift app does, a call or a lost output stops the click, and the lock screen
# plays, pauses, and toggles it. The engine pauses its output on the first
# two; startPlaying starts it again. ztk 1.0.0-beta.16 has no session events
# and no -nowplaying, so these are caught.
set ::outputPaused 0
catch {ztcl::audio configure -command scr::audioEvent}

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

# The pads, and the names the screen shows for each sound. The hat opens a
# choke group, so an open and a closed hat cut each other.
set ::soundName [dict create \
    $kick Kick $snare Snare $hat Hat $shaker Shaker $cowbell Cowbell $conga Conga]
set ::soundShort [dict create \
    $kick K $snare S $hat H $shaker Sh $cowbell Cb $conga Co]
set ::soundChoke [dict create \
    $kick 0 $snare 0 $hat 1 $shaker 0 $cowbell 0 $conga 0]
set ::soundChoices [list $kick $snare $hat $shaker $cowbell $conga]

set ::pads [list \
    [list $kick 1.0 0] \
    [list $snare 0.9 0] \
    [list $hat 0.7 1] \
    [list $shaker 0.6 0] \
    [list $cowbell 0.6 0] \
    [list $conga 0.8 0]]
set ::grooveCfg [groove::config -pads $::pads]

# ---------------------------------------------------------------- helpers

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

proc scr::soundLabel {sound} {
    if {[dict exists $::soundName $sound]} { return [dict get $::soundName $sound] }
    return $sound
}

proc scr::soundLetter {sound} {
    if {[dict exists $::soundShort $sound]} { return [dict get $::soundShort $sound] }
    return ?
}

# The word for a swing ratio.
proc scr::swingWord {r} {
    if {$r < 0.55} { return Straight }
    if {$r < 0.63} { return Light }
    if {$r < 0.70} { return Triplet }
    return Hard
}

# ---------------------------------------------------------------- faders
#
# A canvas has no slider; this draws one and turns a press or a drag into a
# value between MIN and MAX. Each fader stores its geometry and its callback.

proc scr::fader {tag mode x0 x1 y min max cb} {
    set ::fader($tag,min) $min
    set ::fader($tag,max) $max
    set ::fader($tag,x0) $x0
    set ::fader($tag,x1) $x1
    set ::fader($tag,y) $y
    set ::fader($tag,cb) $cb
    .c create line $x0 $y $x1 $y -width 8 -capstyle round -fill #1b2433 \
        -tags [list fader_$tag faderbase_$tag $mode]
    .c create line $x0 $y $x0 $y -width 8 -capstyle round -fill #ffe27a \
        -tags [list fader_$tag faderfill_$tag $mode]
    .c create oval [expr {$x0 - 9}] [expr {$y - 9}] [expr {$x0 + 9}] [expr {$y + 9}] \
        -fill #ffe27a -outline "" -tags [list fader_$tag faderknob_$tag $mode]
    .c bind fader_$tag <Button-1> [list scr::faderPress $tag %x]
    .c bind fader_$tag <B1-Motion> [list scr::faderDrag $tag %x]
}

proc scr::faderDraw {tag value} {
    set min $::fader($tag,min)
    set max $::fader($tag,max)
    if {$value < $min} { set value $min }
    if {$value > $max} { set value $max }
    set ::fader($tag,value) $value
    set x0 $::fader($tag,x0)
    set x1 $::fader($tag,x1)
    set y $::fader($tag,y)
    set frac [expr {double($value - $min) / ($max - $min)}]
    set x [expr {$x0 + $frac * ($x1 - $x0)}]
    .c coords faderfill_$tag $x0 $y $x $y
    .c coords faderknob_$tag [expr {$x - 9}] [expr {$y - 9}] [expr {$x + 9}] [expr {$y + 9}]
}

proc scr::faderFromX {tag x} {
    set min $::fader($tag,min)
    set max $::fader($tag,max)
    set x0 $::fader($tag,x0)
    set x1 $::fader($tag,x1)
    set frac [expr {double($x - $x0) / ($x1 - $x0)}]
    if {$frac < 0} { set frac 0.0 }
    if {$frac > 1} { set frac 1.0 }
    return [expr {$min + $frac * ($max - $min)}]
}

proc scr::faderPress {tag x} {
    set value [scr::faderFromX $tag $x]
    scr::faderDraw $tag $value
    set cb $::fader($tag,cb)
    uplevel #0 [list $cb $value]
}

proc scr::faderDrag {tag x} {
    scr::faderPress $tag $x
}

# ---------------------------------------------------------------- build

proc scr::build {} {
    wm title . "ClickPocket"
    . configure -background #101820
    canvas .c -width $::W -height $::H -background #101820 -highlightthickness 0
    pack .c
    game view . -fit letterbox

    .c create text 180 16 -text "ClickPocket" -fill #8a93a6 -font {Helvetica 15} -tags shared

    # Click / Groove toggle.
    .c create rectangle 96 30 178 62 -fill #ffe27a -outline "" -tags {segclickbg shared}
    .c create text 137 46 -text "Click" -fill #101820 -font {Helvetica 15 bold} -tags {segclicktext shared}
    .c create rectangle 182 30 264 62 -fill #1b2433 -outline "" -tags {seggroovebg shared}
    .c create text 223 46 -text "Groove" -fill #8a93a6 -font {Helvetica 15 bold} -tags {seggroovetext shared}
    foreach tag {segclickbg segclicktext} { .c bind $tag <Button-1> {setMode click} }
    foreach tag {seggroovebg seggroovetext} { .c bind $tag <Button-1> {setMode groove} }

    # ---------------- Click surface

    .c create oval 90 74 270 244 -fill #182130 -outline #2b3648 -width 2 -tags {clickview}
    .c create text 180 150 -text "—" -fill #ffe27a -font {Helvetica 84 bold} -tags {beat clickview}
    .c create text 180 218 -text "" -fill #8a93a6 -font {Helvetica 13} -tags {clickpos clickview}

    # A dot per pulse, drawn by drawBeats.

    .c create rectangle 16 326 106 358 -fill #1b2433 -outline "" -tags {clickmeterbg clickview}
    .c create text 61 342 -text "" -fill #ffffff -font {Helvetica 13 bold} -tags {clickmetertext clickview}
    .c create rectangle 116 326 250 358 -fill #1b2433 -outline "" -tags {clicksubbg clickview}
    .c create text 183 342 -text "" -fill #ffffff -font {Helvetica 13 bold} -tags {clicksubtext clickview}
    .c create rectangle 260 326 344 358 -fill #1b2433 -outline "" -tags {clickgrpbg clickview}
    .c create text 302 342 -text "" -fill #ffffff -font {Helvetica 11 bold} -tags {clickgrptext clickview}
    foreach tag {clickmeterbg clickmetertext} { .c bind $tag <Button-1> scr::cycleClickMeter }
    foreach tag {clicksubbg clicksubtext} { .c bind $tag <Button-1> scr::cycleClickSubdivision }
    foreach tag {clickgrptext clickgrpbg} { .c bind $tag <Button-1> scr::cycleGrouping }

    .c create text 16 380 -text "Swing" -anchor w -fill #8a93a6 -font {Helvetica 11 bold} -tags {cswinglabel clickview}
    scr::fader cswing clickview 92 300 380 0.5 0.75 setClickSwing
    .c create text 344 380 -text "" -anchor e -fill #ffffff -font {Helvetica 11 bold} -tags {cswingval clickview}

    # ---------------- Groove surface

    # Pad labels are drawn by drawPadLabels; the cells by drawGrid.

    .c create rectangle 16 258 104 290 -fill #1b2433 -outline "" -tags {grooveview}
    .c create text 60 274 -text "" -fill #ffffff -font {Helvetica 13 bold} -tags {gmetertext grooveview}
    .c create rectangle 114 258 232 290 -fill #1b2433 -outline "" -tags {grooveview}
    .c create text 173 274 -text "" -fill #ffffff -font {Helvetica 13 bold} -tags {gresolutiontext grooveview}
    .c create rectangle 242 258 344 290 -fill #1b2433 -outline "" -tags {grooveview}
    .c create text 293 274 -text "" -fill #ffffff -font {Helvetica 13 bold} -tags {gbarsbarstext grooveview}
    foreach tag {gmetertext} { .c bind $tag <Button-1> scr::cycleGrooveMeter }
    foreach tag {gresolutiontext} { .c bind $tag <Button-1> scr::cycleResolution }
    foreach tag {gbarsbarstext} { .c bind $tag <Button-1> scr::clickBars }

    .c create text 16 308 -text "Swing" -anchor w -fill #8a93a6 -font {Helvetica 11 bold} -tags {gswinglabel grooveview}
    scr::fader gswing grooveview 92 300 308 0.5 0.75 setGrooveSwing
    .c create text 344 308 -text "" -anchor e -fill #ffffff -font {Helvetica 11 bold} -tags {gswingval grooveview}

    .c create rectangle 16 324 344 356 -fill #1b2433 -outline "" -tags {grooveview}
    .c create text 180 340 -text "" -fill #ffffff -font {Helvetica 12 bold} -tags {padbtntext grooveview}
    .c bind padbtntext <Button-1> cyclePadSound

    .c create text 16 380 -text "Vol" -anchor w -fill #8a93a6 -font {Helvetica 11 bold} -tags {pvollabel grooveview}
    scr::fader pvol grooveview 92 300 380 0.0 1.0 setSelectedPadVolume
    .c create text 344 380 -text "" -anchor e -fill #ffffff -font {Helvetica 11 bold} -tags {pvolval grooveview}

    # ---------------- Transport

    .c create rectangle 20 414 70 454 -fill #1b2433 -outline "" -tags {minusbg shared}
    .c create text 45 434 -text "−" -fill #ffffff -font {Helvetica 20 bold} -tags {minustext shared}
    .c create text 180 430 -text "" -fill #ffe27a -font {Helvetica 26 bold} -tags {tempotext shared}
    .c create text 180 450 -text "BPM" -fill #8a93a6 -font {Helvetica 9} -tags {bpmlabel shared}
    .c create rectangle 290 414 340 454 -fill #1b2433 -outline "" -tags {plusbg shared}
    .c create text 315 434 -text "+" -fill #ffffff -font {Helvetica 20 bold} -tags {plustext shared}
    foreach tag {minusbg minustext} { .c bind $tag <Button-1> {nudgeTempo -1} }
    foreach tag {plusbg plustext} { .c bind $tag <Button-1> {nudgeTempo 1} }

    .c create rectangle 20 468 170 514 -fill #1b2433 -outline "" -tags {tapbg shared}
    .c create text 95 491 -text "Tap" -fill #ffffff -font {Helvetica 16 bold} -tags {taptext shared}
    foreach tag {tapbg taptext} { .c bind $tag <Button-1> scr::tap }

    .c create rectangle 190 468 340 514 -fill #ffe27a -outline "" -tags {startbg shared}
    .c create text 265 491 -text "Start" -fill #101820 -font {Helvetica 16 bold} -tags {starttext shared}
    foreach tag {startbg starttext} { .c bind $tag <Button-1> toggle }

    .c create text 180 538 -text $::audioNote -fill #7ad7ff -font {Helvetica 12} -tags {status shared}
    .c create text 180 562 -text "" -fill #8a93a6 -font {Helvetica 11} \
        -width 340 -justify center -tags {hint shared}

    # The groove playhead, hidden until a groove plays.
    .c create rectangle 0 0 0 0 -outline #ffe27a -width 2 -fill "" -state hidden -tags playhead
}

# ---------------------------------------------------------------- drawing

proc scr::drawBeats {} {
    .c delete beatdot
    lassign [dict get $::clickCfg -meter] beats unit
    set levels [dict get $::clickCfg -levels]
    set ::beatCount $beats
    set spacing [expr {min(40.0, 320.0 / $beats)}]
    set x0 [expr {180.0 - ($beats - 1) * $spacing / 2.0}]

    for {set pulse 0} {$pulse < $beats} {incr pulse} {
        set level [lindex $levels $pulse]
        switch -- $level {
            accent { set fill #ffe27a; set outline ""; set width 1 }
            normal { set fill #c9d4e6; set outline ""; set width 1 }
            ghost  { set fill #4f5f74; set outline ""; set width 1 }
            default { set fill ""; set outline #4f5f74; set width 2 }
        }
        set ::beatFill($pulse) $fill
        set ::beatOutline($pulse) $outline
        set ::beatWidth($pulse) $width
        set x [expr {$x0 + $pulse * $spacing}]
        set id [.c create oval [expr {$x - 9}] 291 [expr {$x + 9}] 309 \
            -fill $fill -outline $outline -width $width \
            -tags [list beatdot beatdot_$pulse clickview]]
        .c bind $id <Button-1> [list tapBeat $pulse]
    }
    .c itemconfigure clickview -state [expr {$::mode eq "click" ? "normal" : "hidden"}]
    scr::lightBeat -1
}

proc scr::lightBeat {pulse} {
    if {![info exists ::beatCount]} { return }
    for {set i 0} {$i < $::beatCount} {incr i} {
        .c itemconfigure beatdot_$i \
            -fill $::beatFill($i) -outline $::beatOutline($i) -width $::beatWidth($i)
    }
    if {$pulse >= 0 && $pulse < $::beatCount} {
        .c itemconfigure beatdot_$pulse -outline #ffe27a -width 3
    }
    set ::lastPulse $pulse
}

proc scr::drawPadLabels {} {
    .c delete padlabel
    set pads [dict get $::grooveCfg -pads]
    for {set pad 0} {$pad < 6} {incr pad} {
        lassign [lindex $pads $pad] sound volume choke
        set y [expr {$::gridTop + $pad * ($::rowH + $::rowGap) + $::rowH / 2}]
        set color [expr {$pad == $::selectedPad ? "#ffe27a" : "#8a93a6"}]
        set id [.c create text 24 $y -text [scr::soundLetter $sound] \
            -fill $color -font {Helvetica 12 bold} -tags {padlabel grooveview padlabel_$pad}]
        .c bind $id <Button-1> [list selectPad $pad]
        .c bind $id <Double-Button-1> [list clearPadRow $pad]
    }
    .c itemconfigure grooveview -state [expr {$::mode eq "groove" ? "normal" : "hidden"}]
    .c raise playhead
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

    # Click.
    lassign [dict get $::clickCfg -meter] cbeats cunit
    set ::clickMeter $cbeats/$cunit
    .c itemconfigure clickmetertext -text $::clickMeter
    set div [dict get $::clickCfg -subdivision]
    .c itemconfigure clicksubtext -text [click::subdivisionLabel $div [dict get $::clickCfg -meter]]
    set groupings [click::groupings [dict get $::clickCfg -meter]]
    if {[llength $groupings] > 1} {
        .c itemconfigure clickgrptext -text [join [dict get $::clickCfg -grouping] +]
        .c itemconfigure clickgrpbg -state normal
        .c itemconfigure clickgrptext -state normal
        .c itemconfigure clickgrptext -fill #ffffff
    } else {
        .c itemconfigure clickgrptext -text ""
        .c itemconfigure clickgrpbg -state hidden
        .c itemconfigure clickgrptext -state hidden
    }
    set swingable [click::swings $div]
    set state [expr {$swingable && $::mode eq "click" ? "normal" : "hidden"}]
    .c itemconfigure cswinglabel -state $state
    foreach item [.c find withtag fader_cswing] { .c itemconfigure $item -state $state }
    .c itemconfigure cswingval -state $state
    if {$swingable} {
        scr::faderDraw cswing [dict get $::clickCfg -swing]
        .c itemconfigure cswingval -text [scr::swingWord [dict get $::clickCfg -swing]]
    }

    # Groove.
    lassign [dict get $::grooveCfg -meter] beats unit
    .c itemconfigure gmetertext -text "$beats/$unit"
    .c itemconfigure gresolutiontext -text [groove::resolutionLabel \
        [dict get $::grooveCfg -resolution] [dict get $::grooveCfg -meter]]
    set bars [dict get $::grooveCfg -bars]
    .c itemconfigure gbarsbarstext -text [expr {$bars == 1 ? "1 bar" : "Bar $::shownBar/2"}]

    set gswingable [groove::swings $::grooveCfg]
    set state [expr {$gswingable && $::mode eq "groove" ? "normal" : "hidden"}]
    .c itemconfigure gswinglabel -state $state
    foreach item [.c find withtag fader_gswing] { .c itemconfigure $item -state $state }
    .c itemconfigure gswingval -state $state
    if {$gswingable} {
        scr::faderDraw gswing [dict get $::grooveCfg -swing]
        .c itemconfigure gswingval -text [scr::swingWord [dict get $::grooveCfg -swing]]
    }

    lassign [groove::pad $::grooveCfg $::selectedPad] sound volume choke
    .c itemconfigure padbtntext -text "Sound: [scr::soundLabel $sound]"
    scr::faderDraw pvol $volume
    .c itemconfigure pvolval -text [format %.0f%% [expr {$volume * 100}]]
    .c itemconfigure pvollabel -text "Vol [scr::soundLetter $sound]"
    scr::nowPlaying
}

proc scr::applyMode {} {
    if {$::mode eq "groove"} {
        .c itemconfigure clickview -state hidden
        .c itemconfigure grooveview -state normal
        .c itemconfigure segclickbg -fill "#1b2433"
        .c itemconfigure segclicktext -fill "#8a93a6"
        .c itemconfigure seggroovebg -fill "#ffe27a"
        .c itemconfigure seggroovetext -fill "#101820"
        scr::setHint "tap a step; tap a pad name to edit it, twice to clear it"
    } else {
        .c itemconfigure grooveview -state hidden
        .c itemconfigure clickview -state normal
        .c itemconfigure segclickbg -fill "#ffe27a"
        .c itemconfigure segclicktext -fill "#101820"
        .c itemconfigure seggroovebg -fill "#1b2433"
        .c itemconfigure seggroovetext -fill "#8a93a6"
        .c itemconfigure playhead -state hidden
        scr::setHint "tap a dot to cycle accent, normal, ghost, mute"
    }
}

proc scr::setHint {text} {
    .c itemconfigure hint -text $text
}

# ---------------------------------------------------------------- editing

proc setMode {m} {
    if {$m eq $::mode} { return }
    if {$::isPlaying} { stopPlaying }
    set ::mode $m
    scr::applyMode
    scr::updateReadouts
}

proc tapBeat {pulse} {
    if {$::mode ne "click"} { return }
    applyClickChange [click::cycleLevel $::clickCfg $pulse]
}

proc tapCell {pad step} {
    if {$::mode ne "groove"} { return }
    applyGrooveChange [groove::cycle $::grooveCfg $pad $step]
}

proc selectPad {pad} {
    set ::selectedPad $pad
    scr::drawPadLabels
    scr::updateReadouts
}

proc clearPadRow {pad} {
    if {$::mode ne "groove"} { return }
    applyGrooveChange [groove::clearRow $::grooveCfg $pad]
}

proc cyclePadSound {} {
    if {$::mode ne "groove"} { return }
    lassign [groove::pad $::grooveCfg $::selectedPad] sound volume choke
    set i [lsearch -exact $::soundChoices $sound]
    set next [lindex $::soundChoices [expr {($i + 1) % [llength $::soundChoices]}]]
    set new [groove::setPadSound $::grooveCfg $::selectedPad $next [dict get $::soundChoke $next]]
    applyGrooveChange $new
}

proc setSelectedPadVolume {v} {
    if {$::mode ne "groove"} { return }
    set v [format %.2f $v]
    applyGrooveChange [groove::setPadVolume $::grooveCfg $::selectedPad $v]
}

proc setClickSwing {r} {
    set r [format %.3f $r]
    set new [click::setSwing $::clickCfg $r]
    if {$new eq $::clickCfg} { return }
    set ::clickCfg $new
    scr::updateReadouts
    if {$::isPlaying && $::mode eq "click" && $::pattern ne ""} {
        catch {ztcl::audio configure $::pattern -swing [click::swingFor $::clickCfg]}
    }
}

proc setGrooveSwing {r} {
    set r [format %.3f $r]
    set new [groove::setSwing $::grooveCfg $r]
    if {$new eq $::grooveCfg} { return }
    set ::grooveCfg $new
    scr::updateReadouts
    if {$::isPlaying && $::mode eq "groove" && $::pattern ne ""} {
        catch {ztcl::audio configure $::pattern -swing [groove::swingFor $::grooveCfg]}
    }
}

# A click edit: a same-shape change swaps the running tracks live; a meter or
# subdivision change restarts on the next bar.
proc applyClickChange {newcfg} {
    if {$newcfg eq $::clickCfg} { return }
    set ::clickCfg $newcfg
    scr::drawBeats
    scr::updateReadouts
    if {$::isPlaying && $::mode eq "click" && $::pattern ne ""} {
        set newSteps [clickStepCount $::clickCfg]
        if {$newSteps == $::playingSteps} {
            catch {ztcl::audio configure $::pattern -tracks [click::tracks $::clickCfg]}
            catch {ztcl::audio configure $::pattern -swing [click::swingFor $::clickCfg]}
        } else {
            scr::restartAtNextBar
        }
    }
}

# A groove edit: same rule, with the grid's step count.
proc applyGrooveChange {newcfg} {
    if {$newcfg eq $::grooveCfg} { return }
    set ::grooveCfg $newcfg
    if {$::shownBar > [dict get $::grooveCfg -bars]} { set ::shownBar 1 }
    scr::drawPadLabels
    scr::drawGrid
    scr::updateReadouts
    if {$::isPlaying && $::mode eq "groove" && $::pattern ne ""} {
        set newSteps [groove::stepCount $::grooveCfg]
        if {$newSteps == $::playingSteps} {
            catch {ztcl::audio configure $::pattern -tracks [groove::tracks $::grooveCfg]}
            catch {ztcl::audio configure $::pattern -swing [groove::swingFor $::grooveCfg]}
        } else {
            scr::restartAtNextBar
        }
    }
}

proc clickStepCount {cfg} {
    lassign [dict get $cfg -meter] beats unit
    return [expr {$beats * [dict get $cfg -subdivision]}]
}

proc scr::cycleClickMeter {} {
    if {$::mode ne "click"} { return }
    set meters {{4 4} {3 4} {5 4} {5 8} {6 8} {7 8} {12 8}}
    set cur [dict get $::clickCfg -meter]
    set i [lsearch -exact $meters $cur]
    set next [lindex $meters [expr {($i + 1) % [llength $meters]}]]
    applyClickChange [click::setMeter $::clickCfg $next]
}

proc scr::cycleClickSubdivision {} {
    if {$::mode ne "click"} { return }
    set options [click::subdivisions [dict get $::clickCfg -meter]]
    set cur [dict get $::clickCfg -subdivision]
    set i [lsearch -exact $options $cur]
    set next [lindex $options [expr {($i + 1) % [llength $options]}]]
    applyClickChange [click::setSubdivision $::clickCfg $next]
}

proc scr::cycleGrouping {} {
    if {$::mode ne "click"} { return }
    set options [click::groupings [dict get $::clickCfg -meter]]
    if {[llength $options] <= 1} { return }
    set cur [dict get $::clickCfg -grouping]
    set i [lsearch -exact $options $cur]
    set next [lindex $options [expr {($i + 1) % [llength $options]}]]
    applyClickChange [click::setGrouping $::clickCfg $next]
}

proc scr::cycleGrooveMeter {} {
    if {$::mode ne "groove"} { return }
    set meters {{4 4} {3 4} {5 4} {5 8} {6 8} {7 8} {12 8}}
    set cur [dict get $::grooveCfg -meter]
    set i [lsearch -exact $meters $cur]
    set next [lindex $meters [expr {($i + 1) % [llength $meters]}]]
    applyGrooveChange [groove::setMeter $::grooveCfg $next]
}

proc scr::cycleResolution {} {
    if {$::mode ne "groove"} { return }
    set options [groove::resolutions [dict get $::grooveCfg -meter]]
    set cur [dict get $::grooveCfg -resolution]
    set i [lsearch -exact $options $cur]
    set next [lindex $options [expr {($i + 1) % [llength $options]}]]
    applyGrooveChange [groove::setResolution $::grooveCfg $next]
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

proc scr::phase {} {
    if {$::fpm <= 0} { return 0.0 }
    set frame [dict get [ztcl::audio position] frame]
    return [expr {($frame - $::origin) / $::fpm}]
}

proc scr::playingBeats {} {
    if {$::playingKind eq "groove"} {
        lassign [dict get $::grooveCfg -meter] beats unit
        return $beats
    }
    lassign [dict get $::clickCfg -meter] beats unit
    return $beats
}

proc startPlaying {} {
    if {!$::live} {
        setStatus "Start needs an audio output"
        return
    }
    if {$::outputPaused} {
        # After a call or a lost output, the output waits for this.
        if {[ztcl::audio cget -device] eq "default" &&
                [catch {ztcl::audio configure -device default}]} {
            setStatus "iOS does not let the click play now"
            return
        }
        set ::outputPaused 0
    }
    set frame [dict get [ztcl::audio position] frame]
    set ::fpm [scr::framesPerPulse]
    set ::origin $frame
    if {$::mode eq "click"} {
        set ::pattern [click::play $::clickCfg -tempo $::bpm]
        set ::playingKind click
        set ::playingSteps [clickStepCount $::clickCfg]
        scr::lightBeat -1
    } else {
        set ::pattern [groove::play $::grooveCfg -tempo $::bpm -in 0]
        set ::playingKind groove
        set ::playingSteps [groove::stepCount $::grooveCfg]
    }
    set ::isPlaying 1
    .c itemconfigure starttext -text "Stop"
    setStatus "playing"
    scr::nowPlaying
}

proc stopPlaying {} {
    if {$::pattern ne ""} { ztcl::audio stop $::pattern }
    set ::pattern ""
    set ::isPlaying 0
    set ::playingKind ""
    .c itemconfigure beat -text "—"
    .c itemconfigure clickpos -text ""
    .c itemconfigure playhead -state hidden
    .c itemconfigure starttext -text "Start"
    scr::lightBeat -1
    setStatus "stopped"
    scr::nowPlaying
}

proc toggle {} {
    if {$::isPlaying} { stopPlaying } else { startPlaying }
}

# One event of the audio session, as a dict (see the -command note above).
proc scr::audioEvent {ev} {
    if {[dict exists $ev interruption]} {
        if {[dict get $ev interruption] eq "began"} {
            set ::outputPaused 1
            # Only the event that stops the click names the cause: headphones
            # out can come with an interruption just after it.
            if {$::isPlaying} {
                stopPlaying
                setStatus "stopped by a call or an alarm"
            }
        }
    } elseif {[dict exists $ev route]} {
        if {[dict exists $ev reason] && [dict get $ev reason] eq "old"} {
            set ::outputPaused 1
            if {$::isPlaying} {
                stopPlaying
                setStatus "stopped: the output went away"
            }
        }
    } elseif {[dict exists $ev remote]} {
        switch -- [dict get $ev remote] {
            play   { if {!$::isPlaying} { startPlaying } }
            pause  { if {$::isPlaying} { stopPlaying } }
            toggle { toggle }
        }
    }
}

# The lock screen: the same title and line as the Swift app.
proc scr::nowPlaying {} {
    if {$::mode eq "groove"} {
        lassign [dict get $::grooveCfg -meter] beats unit
        set line "$::bpm BPM · $beats/$unit · Groove"
    } else {
        lassign [dict get $::clickCfg -meter] beats unit
        set line "$::bpm BPM · $beats/$unit · Click"
    }
    catch {ztcl::audio configure -nowplaying [list title ClickPocket artist $line]}
}

# Rebuild the running pattern on the next bar. A grid-shape edit changes the
# step count, which a live `-tracks` swap refuses.
proc scr::restartAtNextBar {} {
    if {$::pattern ne ""} { ztcl::audio stop $::pattern }
    set beats [scr::playingBeats]
    set into [expr {fmod([scr::phase], $beats)}]
    if {$into < 0} { set into [expr {$into + $beats}] }
    set frame [dict get [ztcl::audio position] frame]
    set next [expr {int($frame + ($beats - $into) * $::fpm)}]
    if {$::playingKind eq "groove"} {
        set ::pattern [groove::play $::grooveCfg -tempo $::bpm -at $next]
        set ::playingSteps [groove::stepCount $::grooveCfg]
    } else {
        set ::pattern [click::play $::clickCfg -tempo $::bpm -at $next]
        set ::playingSteps [clickStepCount $::clickCfg]
    }
    set ::origin $next
    set ::isPlaying 1
}

proc nudgeTempo {delta} {
    set new [expr {$::bpm + $delta}]
    if {$new < 20} { set new 20 }
    if {$new > 300} { set new 300 }
    if {$new == $::bpm} { return }
    set oldPhase [expr {$::isPlaying ? [scr::phase] : 0}]
    set frame [expr {$::isPlaying ? [dict get [ztcl::audio position] frame] : 0}]
    set ::bpm $new
    if {$::isPlaying} {
        set ::fpm [scr::framesPerPulse]
        set ::origin [expr {$frame - $oldPhase * $::fpm}]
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
        if {$muted} {
            scr::lightBeat -1
        } else {
            scr::lightBeat [expr {$beat - 1}]
        }
        return
    }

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
scr::applyMode
scr::drawBeats
scr::drawPadLabels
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

    # A level edit while it plays is a live track swap: the pattern id stays.
    set id $::pattern
    set tracksBefore [dict get [ztcl::audio info $::pattern] tracks]
    set before [lindex [dict get $::clickCfg -levels] 1]
    tapBeat 1
    t [expr {$::pattern eq $id}] "a click level edit keeps the running pattern"
    t [expr {[lindex [dict get $::clickCfg -levels] 1] eq [click::nextLevel $before]}] \
        "the beat dot cycles its level"
    t [expr {[dict get [ztcl::audio info $::pattern] tracks] ne $tracksBefore}] \
        "the running tracks take the edit"
    stopPlaying

    # A meter change resets the levels to its defaults.
    scr::cycleClickMeter
    lassign [dict get $::clickCfg -meter] beats unit
    t [expr {$beats == 3 && $unit == 4}] "the click meter button goes to 3/4"
    t [expr {[llength [dict get $::clickCfg -levels]] == 3}] \
        "the levels follow the new meter"

    # Subdivision cycles and swing is offered only when the steps swing.
    set was [dict get $::clickCfg -subdivision]
    scr::cycleClickSubdivision
    t [expr {[dict get $::clickCfg -subdivision] != $was}] \
        "the click subdivision button changes the steps"
    setClickSwing 0.667
    t [expr {abs([dict get $::clickCfg -swing] - 0.667) < 1e-9}] \
        "the click swing fader sets the ratio"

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

    # Swing and the pad editors.
    setGrooveSwing 0.6
    t [expr {abs([dict get $::grooveCfg -swing] - 0.6) < 1e-9}] \
        "the groove swing fader sets the ratio"
    selectPad 2
    set soundBefore [lindex [groove::pad $::grooveCfg 2] 0]
    cyclePadSound
    t [expr {[lindex [groove::pad $::grooveCfg 2] 0] ne $soundBefore}] \
        "the sound button cycles the selected pad"
    setSelectedPadVolume 0.42
    t [expr {abs([lindex [groove::pad $::grooveCfg 2] 1] - 0.42) < 1e-9}] \
        "the volume fader sets the selected pad"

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

    # A step edit while playing swaps the tracks live, same pattern id.
    set id $::pattern
    set tracks [groove::tracks $::grooveCfg]
    tapCell 0 0
    t [expr {$::pattern eq $id}] "a step edit while playing swaps the tracks live"
    t [expr {[dict get [ztcl::audio info $::pattern] tracks] eq \
        [groove::tracks $::grooveCfg]}] "the running tracks take the step"
    ztcl::audio render 600
    update
    draw 0
    t [expr {[catch {ztcl::audio position -heard $::pattern}] == 0}] \
        "the swapped groove still reports a position"

    # A shape edit (resolution) cannot keep the step count, so it restarts.
    set old $::pattern
    scr::cycleResolution
    t [expr {$::isPlaying && $::pattern ne "" && $::pattern ne $old}] \
        "a resolution edit while playing restarts on the next bar"
    ztcl::audio render 1000
    update
    draw 0
    t [expr {[catch {ztcl::audio position -heard $::pattern}] == 0}] \
        "the restarted groove reports a position"

    # Switching modes stops playback.
    setMode click
    t [expr {!$::isPlaying}] "switching to Click stops playback"

    # The events of the audio session (ztcl#1141), given by hand.
    startPlaying
    scr::audioEvent {interruption began}
    t [expr {!$::isPlaying && $::outputPaused}] "a call stops the click"
    scr::audioEvent {remote toggle}
    t [expr {$::isPlaying && !$::outputPaused}] "the lock screen starts it again"
    scr::audioEvent {route headphones reason old lead 12}
    t [expr {!$::isPlaying}] "headphones out stop the click"
    scr::audioEvent {interruption began}
    t [expr {[.c itemcget status -text] eq "stopped: the output went away"}] \
        "an interruption after it keeps the cause \[[.c itemcget status -text]\]"
    scr::audioEvent {route speaker reason new lead 5}
    t [expr {!$::isPlaying}] "a new output does not start it"
    scr::audioEvent {remote play}
    t [expr {$::isPlaying}] "the lock screen's play starts it"
    scr::audioEvent {remote pause}
    t [expr {!$::isPlaying}] "the lock screen's pause stops it"

    # Clearing a groove row empties it.
    setMode groove
    set row 0
    set trackBefore [lindex [dict get $::grooveCfg -hits] $row]
    clearPadRow $row
    set allDot 1
    foreach v [lindex [dict get $::grooveCfg -hits] $row] {
        if {$v ne "."} { set allDot 0 }
    }
    t $allDot "clearing a pad row empties it"
    t [expr {[lindex [dict get $::grooveCfg -hits] $row] ne $trackBefore}] \
        "and the row is not the one it was"

    puts "\n[expr {${::checkpass} + ${::checkfail}}] checks, ${::checkfail} failed"
    if {$::checkfail} { exit 1 }
    exit 0
}
