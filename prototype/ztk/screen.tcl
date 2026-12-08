# screen.tcl -- ClickPocket's first ztk screen: the click and the beat numeral.
#
#   ztk --allow audio,event,file,channels prototype/ztk/screen.tcl
#
# The button starts the same 4/4 click as `click.tcl`, and `game loop -draw`
# reads the beat from `ztcl::audio position -heard`, so the numeral is the beat
# the listener hears, not the beat the scheduler has reached.
#
# A headless smoke test, with no sound card:
#
#   ztk --headless --allow audio,event,file,channels prototype/ztk/screen.tcl test

set here [file dirname [info script]]
source [file join $here click.tcl]

interp alias {} game {} ztk::game

set ::bpm 120
set ::meter {4 4}
set ::pattern ""
set ::live 0
set ::lastBeat 0
set ::lastBar 0

# ---------------------------------------------------------------- the engine

if {[catch {ztcl::audio configure -device default} err]} {
    # No live output (a plain host, or a test run): keep the screen usable and
    # say why Start cannot play.
    ztcl::audio configure -device offline -rate 48000
    set ::audioNote "no live audio"
} else {
    set ::live 1
    set ::audioNote ""
}

set accent [ztcl::audio load -wave sine -freq 1500 -length 30 -decay 25 -sustain 0]
set beat   [ztcl::audio load -wave sine -freq 1000 -length 30 -decay 25 -sustain 0]
set sub    [ztcl::audio load -wave noise -length 20 -decay 15 -sustain 0]
set ::cfg [click::config -meter $::meter -subdivision 2 -swing 0.5 \
    -accent [list $accent 1.0] -beat [list $beat 0.8] -sub [list $sub 0.6]]

# ---------------------------------------------------------------- the screen

wm title . "ClickPocket"
. configure -background #101820

canvas .c -width 360 -height 640 -background #101820 -highlightthickness 0
pack .c

.c create text 180 70 -text "ClickPocket" -fill #8a93a6 -font {Helvetica 18}
.c create oval 70 130 290 370 -fill #182130 -outline #2b3648 -width 2
.c create text 180 250 -text "—" -fill #ffe27a -font {Helvetica 120 bold} -tags beat
.c create text 180 410 -text "" -fill #ffffff -font {Helvetica 20} -tags pos
.c create text 180 454 -text "$::bpm BPM · 4/4" -fill #8a93a6 -font {Helvetica 16} -tags tempo
.c create text 180 502 -text $::audioNote -fill #7ad7ff -font {Helvetica 13} -tags status
.c create rectangle 70 545 290 600 -fill #ffe27a -outline "" -tags startbg
.c create text 180 572 -text "Start" -fill #101820 -font {Helvetica 20 bold} -tags starttext
.c bind startbg <Button-1> toggle
.c bind starttext <Button-1> toggle

game view . -fit letterbox

# ---------------------------------------------------------------- the loop

proc draw {frac} {
    if {$::pattern eq ""} { return }
    if {[catch {ztcl::audio position -heard $::pattern} at]} { return }
    set bar [dict get $at bar]
    set beat [dict get $at beat]
    set ::lastBar $bar
    set ::lastBeat $beat
    .c itemconfigure beat -text $beat
    .c itemconfigure pos -text "bar $bar · beat $beat"
}

# ---------------------------------------------------------------- the button

proc toggle {} {
    if {$::pattern ne ""} {
        ztcl::audio stop $::pattern
        set ::pattern ""
        .c itemconfigure starttext -text "Start"
        .c itemconfigure beat -text "—"
        .c itemconfigure pos -text ""
        .c itemconfigure status -text "stopped"
        return
    }
    if {!$::live} {
        .c itemconfigure status -text "Start needs an audio output"
        return
    }
    if {[catch {click::play $::cfg -tempo $::bpm} id]} {
        .c itemconfigure status -text $id
        return
    }
    set ::pattern $id
    .c itemconfigure starttext -text "Stop"
    .c itemconfigure status -text "playing"
}

game loop -draw draw

# ---------------------------------------------------------------- smoke test

if {[lindex $argv 0] eq "test"} {
    if {$::pattern ne ""} { ztcl::audio stop $::pattern }
    ztcl::audio configure -device offline -rate 48000
    set ::live 1
    set ::pattern ""
    toggle
    ztcl::audio render 2100
    update
    draw 0
    set ok [expr {$::lastBeat >= 1 && $::lastBeat <= 4 && $::lastBar == 2}]
    puts "screen test: bar $::lastBar beat $::lastBeat [expr {$ok ? {ok} : {FAIL}}]"
    exit [expr {$ok ? 0 : 1}]
}
