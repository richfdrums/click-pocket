# samples-demo.tcl -- play ClickPocket's real kit through ztcl.
#
# The app ships 286 ALAC CAF recordings: 3 velocity layers of 4 takes for each
# drum. ztcl beta.14 loads WAV only, so convert them first (lossless):
#
#   ./prototype/ztk/convert-samples.sh
#   ztcl --allow audio,file,channels,event --tclsh prototype/ztk/samples-demo.tcl
#   ztcl --allow audio,file,channels,event --tclsh prototype/ztk/samples-demo.tcl --play
#
# The offline run proves the samples play, and how a velocity picks a layer:
# the soft, medium, and hard counts are three different recordings, not one
# recording at three gains. --play also sends two bars to the default output.

set here [file dirname [info script]]
source [file join $here groove.tcl]

set args [expr {[info exists ::argv] ? $::argv : {}}]
set dir [expr {[lindex $args 0] ne "" && [lindex $args 0] ne "--play" \
    ? [lindex $args 0] : "build/samples-wav"}]
set wantPlay [expr {[lsearch -exact $args --play] >= 0}]

if {![file isdirectory $dir]} {
    puts "no samples in $dir"
    puts "run ./prototype/ztk/convert-samples.sh first"
    exit 1
}

ztcl::audio configure -device offline -rate 48000

# The three layers of a kit drum: soft 0.4, medium 0.7, hard 1.0, with the
# takes the folder holds (four for the kit, two for the percussion). The names
# are `kit.kick-vLAYER-TAKE.wav`.
proc layered {dir name} {
    set spec {}
    foreach {top layer} {0.4 1 0.7 2 1.0 3} {
        set takes [lsort [glob -nocomplain -directory $dir "$name-v$layer-*.wav"]]
        if {![llength $takes]} { error "no layer $layer for $name in $dir" }
        lappend spec $top $takes
    }
    return $spec
}

proc need {path} {
    if {![file exists $path]} { error "missing $path" }
}

# ---------------------------------------------------------------- load

set pads {}
foreach {pad name volume choke} {
    Kick   kit.kick       0.9 0
    Snare  kit.snare      0.8 0
    Hat    kit.hatClosed  0.5 1
    Open   kit.hatOpen    0.45 1
    Conga  perc.conga     0.7 0
    Bell   perc.cowbell   0.5 0
} {
    foreach {top takes} [layered $dir $name] {
        foreach t $takes { need $t }
    }
    set sound [ztcl::audio load -layers [layered $dir $name]]
    lappend pads [list $sound $volume $choke]
    puts [format "%-6s %-18s vol %.2f %s" $pad $name $volume [ztcl::audio info $sound]]
}

# ---------------------------------------------------------------- a beat

# The first bar of a rock beat, with the dynamics in the recordings: the hats
# go soft-medium-hard, and the snare's backbeat is hard.
set hits [list \
    {h . . . h . . .} \
    {. . . . h . . .} \
    {m s m s m s m s} \
    {. . . . . . . .} \
    {. . . . . . . .} \
    {. . . . . . . .}]

set cfg [groove::config -meter {4 4} -resolution 2 -pads $pads -hits $hits]
puts "\npattern: [dict get $cfg -hits]"

proc peak {bytes} {
    binary scan $bytes s* samples
    set most 0
    foreach s $samples {
        if {$s < 0} { set s [expr {-$s}] }
        if {$s > $most} { set most $s }
    }
    return $most
}

set p [groove::play $cfg -tempo 96 -in 0]
set bytes [ztcl::audio render 3000]
ztcl::audio stop $p
update
puts "one bar at 96 BPM renders [expr {[string length $bytes] / 4}] stereo frames, peak [peak $bytes]"

# ---------------------------------------------------------------- layers

# One hit of the kick at each velocity: each is a different recording.
proc oneShot {dir name velocity} {
    set layer [dict get {soft 1 medium 2 hard 3} $velocity]
    set sound [ztcl::audio load [file join $dir "$name-v$layer-1.wav"]]
    set p [ztcl::audio pattern [list $sound {1.0}]]
    set bytes [ztcl::audio render 400]
    ztcl::audio stop $p
    ztcl::audio unload $sound
    return [peak $bytes]
}
puts "\nkick, one recording per layer:"
foreach velocity {soft medium hard} {
    puts [format "  %-6s peak %s" $velocity [oneShot $dir kit.kick $velocity]]
}
puts "the soft, medium, and hard hits are three different files, not one at three gains."

# ---------------------------------------------------------------- play

if {$wantPlay} {
    if {[catch {ztcl::audio configure -device default} err]} {
        puts "\n--play: no default output ($err)"
    } else {
        set p [groove::play $cfg -tempo 96 -loop 2 -in 0]
        puts "\nplaying two bars on the default output..."
        set ::done 0
        after 5200 {set ::done 1}
        vwait ::done
        ztcl::audio stop $p
        puts "stopped"
    }
}
