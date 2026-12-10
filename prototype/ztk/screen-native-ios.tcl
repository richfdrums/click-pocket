# screen-native-ios.tcl -- the click on the native views of UIKit.
#
#   ztk --ios --device "iPhone 17" prototype/ztk/screen-native-ios.tcl \
#       prototype/ztk/click.tcl
#
# This is the exploratory answer to "could the screen be native?" It builds a
# ztk::ios::NavigationStack with a Screen and the views that map to the click:
# a label for the beat numeral, segmented controls for the meter and
# subdivision, a slider for swing, buttons for tempo, Tap, and Start/Stop, and
# a label for the status. It drives the same click.tcl model as the canvas screen, with
# the same live-swap rule.
#
# It is a companion, not a replacement: ztk::ios has no step grid, and the
# groove's six pads would be a custom view either way. The swing slider is
# ztk::ios::Slider (ztk#1911), which is on ztk main after beta.16. The canvas stays the portable path; see README "Native iOS controls".
#
# A headless test, with the fake native views:
#
#   ztk --headless --fake-native ios --allow audio,event,file,channels \
#       prototype/ztk/screen-native-ios.tcl test

set here [file dirname [info script]]
source [file join $here click.tcl]

set ::bpm 120
set ::pattern ""
set ::isPlaying 0
set ::live 0
set ::playingSteps 0
set ::origin 0
set ::fpm 1.0
set ::argv0 [expr {[info exists ::argv] ? [lindex $::argv 0] : ""}]

namespace eval native {}

# ---------------------------------------------------------------- the model

proc native::clickSteps {} {
    lassign [dict get $::clickCfg -meter] beats unit
    return [expr {$beats * [dict get $::clickCfg -subdivision]}]
}

proc native::framesPerPulse {} {
    return [expr {60.0 * [ztcl::audio cget -rate] / $::bpm}]
}

proc native::phase {} {
    if {$::fpm <= 0} { return 0.0 }
    set frame [dict get [ztcl::audio position] frame]
    return [expr {($frame - $::origin) / $::fpm}]
}

# The same rule as screen.tcl: a same-shape edit goes to the running pattern,
# a change of step count restarts it on the next bar.
proc native::apply {newcfg} {
    if {$newcfg eq $::clickCfg} { return }
    set ::clickCfg $newcfg
    native::refresh
    if {!$::isPlaying || $::pattern eq ""} { return }
    if {[native::clickSteps] == $::playingSteps} {
        catch {ztcl::audio configure $::pattern -tracks [click::tracks $::clickCfg]}
        catch {ztcl::audio configure $::pattern -swing [click::swingFor $::clickCfg]}
    } else {
        native::restart
    }
}

proc native::restart {} {
    if {$::pattern ne ""} { ztcl::audio stop $::pattern }
    lassign [dict get $::clickCfg -meter] beats unit
    set into [expr {fmod([native::phase], $beats)}]
    if {$into < 0} { set into [expr {$into + $beats}] }
    set frame [dict get [ztcl::audio position] frame]
    set next [expr {int($frame + ($beats - $into) * $::fpm)}]
    set ::pattern [click::play $::clickCfg -tempo $::bpm -at $next]
    set ::playingSteps [native::clickSteps]
    set ::origin $next
    set ::isPlaying 1
}

# ---------------------------------------------------------------- the views

proc native::build {} {
    set ::screen [ztk::ios::Screen new -title ClickPocket]

    set ::beat [$::screen add label -text "—" -font largeTitle -align center]
    set ::pos [$::screen add label -text "" -font footnote -color secondaryLabel \
        -align center]

    $::screen add label -text "Meter" -font headline
    set ::meter [$::screen add segmented \
        -items {4/4 3/4 5/4 7/8} -selected 0 -command native::pickMeter]

    $::screen add label -text "Subdivision" -font headline
    set ::sub [$::screen add segmented -items {Off 8ths} -selected 1 \
        -command native::pickSub]

    set ::swingLabel [$::screen add label -text "Swing: Straight" -font headline]
    set ::swing [$::screen add slider -from 0.5 -to 0.75 -value 0.5 \
        -command native::pickSwing]

    set row [$::screen add stack -axis horizontal -spacing 12]
    set ::minus [$row add button -text "−" -style gray -command native::slower]
    set ::tempo [$row add label -text "120 BPM" -font title2 -align center]
    set ::plus [$row add button -text "+" -style gray -command native::faster]

    $::screen add button -text "Tap" -style tinted -command native::tap
    set ::start [$::screen add button -text "Start" -command native::toggle]
    set ::status [$::screen add label -text "" -font footnote -color secondaryLabel]

    set ::nav [ztk::ios::NavigationStack new $::screen]
    ztk::ios::app root $::nav
}

# The views do not know the model, so redraw them from it after every edit.
proc native::refresh {} {
    lassign [dict get $::clickCfg -meter] beats unit
    set m "$beats/$unit"
    set meters {4/4 3/4 5/4 7/8}
    set i [lsearch -exact $meters $m]
    if {$i >= 0} { $::meter configure -selected $i }

    set options [click::subdivisions [dict get $::clickCfg -meter]]
    set labels [lmap d $options {click::subdivisionLabel $d [dict get $::clickCfg -meter]}]
    set div [dict get $::clickCfg -subdivision]
    set i [lsearch -exact $options $div]
    if {$i >= 0} { $::sub configure -items $labels -selected $i }

    # Set the slider only when the model moved away from it, so a drag is
    # not fought. UIKit keeps a 32-bit float, hence the tolerance.
    set r [dict get $::clickCfg -swing]
    if {abs([$::swing cget -value] - $r) > 0.001} { $::swing configure -value $r }
    $::swingLabel configure -text "Swing: [native::swingWord $r]"

    $::tempo configure -text "$::bpm BPM"
    $::start configure -text [expr {$::isPlaying ? "Stop" : "Start"}]
    native::beat
}

proc native::beat {} {
    if {!$::isPlaying || $::pattern eq ""} {
        $::beat configure -text "—"
        $::pos configure -text ""
        return
    }
    if {[catch {ztcl::audio position -heard $::pattern} at]} { return }
    $::beat configure -text [dict get $at beat]
    $::pos configure -text "bar [dict get $at bar] · step [dict get $at step]"
}

# ---------------------------------------------------------------- actions

proc native::pickMeter {args} {
    set meters {{4 4} {3 4} {5 4} {7 8}}
    set index [$::meter cget -selected]
    if {$index < 0 || $index >= [llength $meters]} { return }
    native::apply [click::setMeter $::clickCfg [lindex $meters $index]]
}

proc native::pickSub {args} {
    set options [click::subdivisions [dict get $::clickCfg -meter]]
    set index [$::sub cget -selected]
    if {$index < 0 || $index >= [llength $options]} { return }
    native::apply [click::setSubdivision $::clickCfg [lindex $options $index]]
}

# The slider runs this with its value on each change of a drag.
proc native::pickSwing {value} {
    native::apply [click::setSwing $::clickCfg [expr {round($value * 1000) / 1000.0}]]
}

# The same words as the canvas screen's fader.
proc native::swingWord {r} {
    if {$r < 0.55} { return Straight }
    if {$r < 0.63} { return Light }
    if {$r < 0.70} { return Triplet }
    return Hard
}

proc native::faster {args} { native::tempo +5 }
proc native::slower {args} { native::tempo -5 }

proc native::tempo {delta} {
    set new [expr {$::bpm + $delta}]
    if {$new < 20} { set new 20 }
    if {$new > 300} { set new 300 }
    if {$new == $::bpm} { return }
    set phase [expr {$::isPlaying ? [native::phase] : 0}]
    set frame [expr {$::isPlaying ? [dict get [ztcl::audio position] frame] : 0}]
    set ::bpm $new
    if {$::isPlaying} {
        set ::fpm [native::framesPerPulse]
        set ::origin [expr {$frame - $phase * $::fpm}]
        catch {ztcl::audio tempo $::pattern $::bpm -bar 1}
    }
    native::refresh
}

proc native::tap {args} {
    set now [clock milliseconds]
    lappend ::taps $now
    if {[llength $::taps] > 5} { set ::taps [lrange $::taps end-4 end] }
    set m [llength $::taps]
    if {$m < 2} { return }
    set sum 0
    for {set i 1} {$i < $m} {incr i} { incr sum [expr {[lindex $::taps $i] - [lindex $::taps $i-1]}] }
    set avg [expr {double($sum) / ($m - 1)}]
    if {$avg <= 0} { return }
    set tapped [expr {int(round(60000.0 / $avg))}]
    if {$tapped >= 20 && $tapped <= 300} { native::tempo [expr {$tapped - $::bpm}] }
}

proc native::toggle {args} {
    if {$::isPlaying} {
        if {$::pattern ne ""} { ztcl::audio stop $::pattern }
        set ::pattern ""
        set ::isPlaying 0
        $::status configure -text "stopped"
    } else {
        set frame [dict get [ztcl::audio position] frame]
        set ::fpm [native::framesPerPulse]
        set ::origin $frame
        set ::pattern [click::play $::clickCfg -tempo $::bpm]
        set ::playingSteps [native::clickSteps]
        set ::isPlaying 1
        $::status configure -text "playing"
    }
    native::refresh
}

# ---------------------------------------------------------------- audio

proc native::audio {} {
    set accent [ztcl::audio load -wave sine -freq 1500 -length 30 -decay 25 -sustain 0]
    set beat   [ztcl::audio load -wave sine -freq 1000 -length 30 -decay 25 -sustain 0]
    set sub    [ztcl::audio load -wave noise -length 20 -decay 15 -sustain 0]
    set ::clickCfg [click::config -meter {4 4} -subdivision 2 -swing 0.5 \
        -accent [list $accent 1.0] -beat [list $beat 0.8] -sub [list $sub 0.6]]
}

# ---------------------------------------------------------------- run

if {![namespace exists ztk::ios]} {
    puts "ztk::ios is only in an iOS app:"
    puts "  ztk --ios prototype/ztk/screen-native-ios.tcl prototype/ztk/click.tcl"
    exit 0
}

if {[catch {ztcl::audio configure -device default} err]} {
    ztcl::audio configure -device offline -rate 48000
    set ::live 0
} else {
    set ::live 1
}
native::audio
native::build
native::refresh

if {$::argv0 eq "test"} {
    set ::pass 0
    set ::fail 0
    proc t {cond msg} {
        if {$cond} { incr ::pass; puts "ok   $msg" } else { incr ::fail; puts "FAIL $msg" }
    }

    ztcl::audio configure -device offline -rate 48000
    set ::live 1

    t [expr {[llength [$::screen views]] == 12}] "the screen has its 12 views"
    t [expr {[$::beat cget -text] eq "—"}] "the beat starts empty"

    native::toggle
    ztcl::audio render 2100
    update
    native::beat
    t [expr {[$::pos cget -text] eq "bar 2 · step 1"}] \
        "the native beat reads the heard clock \[[$::pos cget -text]\]"
    t [expr {[$::start cget -text] eq "Stop"}] "Start becomes Stop"

    # A swing edit swaps live: same pattern id.
    set id $::pattern
    $::swing invoke 0.667
    update
    t [expr {$::pattern eq $id}] "a swing drag swaps the running pattern"
    t [expr {abs([dict get $::clickCfg -swing] - 0.667) < 1e-9}] \
        "the swing slider sets the ratio"
    t [expr {[$::swingLabel cget -text] eq "Swing: Triplet"}] \
        "the swing label names the feel"

    # A meter edit changes the step count, so it restarts.
    set old $::pattern
    $::meter invoke 3
    update
    lassign [dict get $::clickCfg -meter] beats unit
    t [expr {$beats == 7 && $unit == 8}] "the meter control goes to 7/8"
    t [expr {$::pattern ne $old && $::pattern ne ""}] \
        "a meter change restarts on the next bar"
    t [expr {[$::sub cget -items] eq {Off 16ths}}] \
        "the subdivision control follows the meter"

    $::sub invoke 1
    update
    t [expr {[dict get $::clickCfg -subdivision] == 2}] \
        "the subdivision control sets 16ths in 7/8"

    $::plus invoke
    update
    t [expr {$::bpm == 125}] "the tempo button adds 5 BPM"

    native::toggle
    t [expr {!$::isPlaying}] "Stop stops the click"
    t [expr {[$::start cget -text] eq "Start"}] "Stop becomes Start"

    ztcl::audio render 200
    update
    puts "\n[expr {${::pass} + ${::fail}}] checks, ${::fail} failed"
    if {$::fail} { exit 1 }
    exit 0
}

# Poll the heard clock for the labels, as the canvas screen does per frame.
if {$::live} {
    proc native::poll {} {
        native::beat
        after 50 native::poll
    }
    after 50 native::poll
}
