# demo.tcl -- render a click to a WAV you can play with afplay.
#
#   ztcl --allow audio,event,file,channels --tclsh demo.tcl OUT.wav [MS]
#
# The live device is not wired into the macOS host yet, so this renders with
# -device offline and wraps the PCM in a WAV header. `--tclsh` is what gives
# the script its arguments; without it, ztcl reads every word as a script.

source [file join [file dirname [info script]] click.tcl]

set out [lindex $argv 0]
set ms  [expr {[llength $argv] > 1 ? [lindex $argv 1] : 4000}]
if {$out eq ""} {
    error "usage: ztcl --allow audio,event,file,channels --tclsh demo.tcl OUT.wav \[MS\]"
}

ztcl::audio configure -device offline -rate 48000
set accent [ztcl::audio load -wave sine -freq 1500 -length 30 -decay 25 -sustain 0]
set beat   [ztcl::audio load -wave sine -freq 1000 -length 30 -decay 25 -sustain 0]
set sub    [ztcl::audio load -wave noise -length 20 -decay 15 -sustain 0]

set cfg [click::config -meter {4 4} -subdivision 2 -swing 0.667 \
    -accent [list $accent 1.0] -beat [list $beat 0.8] -sub [list $sub 0.6]]

click::play $cfg -tempo 120
set pcm [ztcl::audio render $ms]
update

set size [string length $pcm]
# ztcl's binary format spells little-endian as i (32-bit) and s (16-bit).
set header [binary format a4ia4a4issiissa4i \
    "RIFF" [expr {36 + $size}] "WAVE" \
    "fmt " 16 1 2 48000 192000 4 16 \
    "data" $size]

set f [open $out wb]
fconfigure $f -translation binary
puts -nonewline $f $header$pcm
close $f

puts "wrote $out ([expr {$ms / 1000.0}] s, $size bytes of PCM)"
puts "play it: afplay $out"
