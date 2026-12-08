# groove-demo.tcl -- render the default rock groove to a WAV.
#
#   ztcl --allow audio,event,file,channels --tclsh groove-demo.tcl OUT.wav [MS]
#
# The sounds are synthesized, so the demo needs no samples. `--tclsh` is what
# gives the script its arguments; without it, ztcl reads every word as a script.

source [file join [file dirname [info script]] groove.tcl]

set out [lindex $argv 0]
set ms  [expr {[llength $argv] > 1 ? [lindex $argv 1] : 4000}]
if {$out eq ""} {
    error "usage: ztcl --allow audio,event,file,channels --tclsh groove-demo.tcl OUT.wav \[MS\]"
}

ztcl::audio configure -device offline -rate 48000

set kick    [ztcl::audio load -wave sine -freq 60 -length 120 -decay 110 -sustain 0]
set snare   [ztcl::audio load -wave noise -length 90 -decay 80 -sustain 0]
set hat     [ztcl::audio load -wave noise -length 30 -decay 25 -sustain 0]
set shaker  [ztcl::audio load -wave noise -length 40 -decay 35 -sustain 0]
set cowbell [ztcl::audio load -wave square -freq 800 -length 90 -decay 80 -sustain 0]
set conga   [ztcl::audio load -wave sine -freq 300 -length 90 -decay 80 -sustain 0]

set pads [list \
    [list $kick 1.0 0] \
    [list $snare 0.9 0] \
    [list $hat 0.7 1] \
    [list $shaker 0.6 0] \
    [list $cowbell 0.6 0] \
    [list $conga 0.8 0]]

# No -hits: 4/4, one bar, 8ths gets the rock beat (kick on 1 and 3, snare on
# 2 and 4, alternating hard and medium hats).
set cfg [groove::config -pads $pads]
groove::play $cfg -tempo 120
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
