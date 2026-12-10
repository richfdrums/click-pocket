# samples-check.tcl -- what ztcl::audio load accepts, measured, not assumed.
#
# The sound files are built here, in Tcl, so the test needs no encoder, no
# fixture, and no network. It runs with the offline device, which decodes
# exactly what the host device decodes (see the note at the bottom).
#
#   ztcl --allow audio,file,channels,event prototype/ztk/samples-check.tcl
#
# Exit status is 0 when every test passes.

namespace eval check {
    variable pass 0
    variable fail 0
}

proc check::ok {cond msg} {
    if {$cond} {
        incr ::check::pass
        puts "ok   $msg"
    } else {
        incr ::check::fail
        puts "FAIL $msg"
    }
}

proc check::eq {got want msg} {
    check::ok [expr {$got eq $want}] "$msg \[got {$got}, want {$want}\]"
}

proc check::near {got want msg} {
    check::ok [expr {abs($got - $want) < 1e-6}] "$msg \[got {$got}, want {$want}\]"
}

proc check::fails {script pattern msg} {
    set code [catch {uplevel 1 $script} err]
    set hit [expr {$code && [string match $pattern $err]}]
    check::ok $hit "$msg \[$err\]"
}

# ---------------------------------------------------------------- WAV bytes
#
# A WAV is a RIFF header and a fmt chunk; PCM carries the samples after a data
# chunk header, and float needs format tag 3 and a fact chunk. Sample data is
# little-endian; 8-bit PCM is unsigned, the rest signed.

namespace eval wav {}

proc wav::header {channels bits rate frames float} {
    set bytes [expr {$bits / 8}]
    set dataSize [expr {$frames * $channels * $bytes}]
    set tag [expr {$float ? 3 : 1}]
    set fact [expr {$float ? "fact[binary format i 4][binary format i $frames]" : ""}]
    set extra [expr {$float ? 12 : 0}]
    set h "RIFF[binary format i [expr {4 + 24 + $extra + 8 + $dataSize}]]WAVE"
    append h "fmt [binary format i 16][binary format ssiiss \
        $tag $channels $rate [expr {$rate * $channels * $bytes}] \
        [expr {$channels * $bytes}] $bits]"
    append h $fact
    append h "data[binary format i $dataSize]"
    return $h
}

# wav::bytes CHANNELS BITS RATE MS ?FLOAT? -- a quiet 440 Hz tone.
proc wav::bytes {channels bits rate ms {float 0}} {
    set frames [expr {int($rate * $ms / 1000)}]
    set bytes [expr {$bits / 8}]
    set out [wav::header $channels $bits $rate $frames $float]
    for {set frame 0} {$frame < $frames} {incr frame} {
        set v [expr {sin(2 * 3.14159265358979 * 440 * $frame / $rate)}]
        for {set c 0} {$c < $channels} {incr c} {
            if {$float} {
                append out [binary format f $v]
            } elseif {$bits == 8} {
                append out [binary format cu [expr {int(128 + 60 * $v)}]]
            } elseif {$bits == 16} {
                append out [binary format s [expr {int(12000 * $v)}]]
            } elseif {$bits == 24} {
                set n [expr {int(3000000 * $v)}]
                if {$n < 0} { set n [expr {$n + 0x1000000}] }
                append out [binary format cucucu \
                    [expr {$n & 0xff}] [expr {($n >> 8) & 0xff}] [expr {($n >> 16) & 0xff}]]
            } else {
                append out [binary format i [expr {int(700000000 * $v)}]]
            }
        }
    }
    return $out
}

# wav::write PATH CHANNELS BITS RATE MS ?FLOAT? -- write the bytes to a file.
proc wav::write {path channels bits rate ms {float 0}} {
    set f [open $path w]
    fconfigure $f -translation binary
    puts -nonewline $f [wav::bytes $channels $bits $rate $ms $float]
    close $f
    return $path
}

# ---------------------------------------------------------------- setup

set ::dir [file join [file tempdir] clickpocket-samples-test]
file delete -force $::dir
file mkdir $::dir
proc cleanup {} { catch {file delete -force $::dir} }
namespace eval check { variable dir $::dir }

ztcl::audio configure -device offline -rate 48000
check::eq [ztcl::audio cget -device] offline "the offline device is in use"
check::eq [ztcl::audio cget -rate] 48000 "at 48 kHz"

# load a file and unload it; returns its `info`, or the error text
proc probe {path} {
    if {[catch {ztcl::audio load $path} id]} { return -code error $id }
    set info [ztcl::audio info $id]
    ztcl::audio unload $id
    return $info
}

# ---------------------------------------------------------------- PCM

proc test-pcm {} {
    puts "\n-- PCM bit depths and channels"

    foreach {bits want} {8 4800 16 4800 24 4800 32 4800} {
        set p [wav::write [file join $::dir "pcm$bits.wav"] 2 $bits 48000 100]
        check::eq [probe $p] "type sound frames 4800 gain 1 length 100" \
            "$bits-bit stereo PCM loads whole"
    }

    set p [wav::write [file join $::dir pcm-mono.wav] 1 16 48000 100]
    check::eq [probe $p] "type sound frames 4800 gain 1 length 100" \
        "mono PCM loads whole"
    set p [wav::write [file join $::dir pcm-stereo.wav] 2 16 48000 100]
    check::eq [probe $p] "type sound frames 4800 gain 1 length 100" \
        "stereo PCM loads whole"

    check::eq [probe [wav::write [file join $::dir float.wav] 2 32 48000 100 1]] \
        "type sound frames 4800 gain 1 length 100" "32-bit float loads whole"
    check::eq [probe [wav::write [file join $::dir float-mono.wav] 1 32 48000 50 1]] \
        "type sound frames 2400 gain 1 length 50" "mono float loads whole"

    # A zero-length file is a WAV with no samples; it still loads, at length 0.
    set p [wav::write [file join $::dir empty.wav] 1 16 48000 0]
    check::eq [probe $p] "type sound frames 0 gain 1 length 0" "an empty WAV loads at length 0"
}

# ---------------------------------------------------------------- rates

proc test-rates {} {
    puts "\n-- sample rates resample to the device"

    foreach rate {22050 44100 48000 96000} {
        set p [wav::write [file join $::dir "rate$rate.wav"] 1 16 $rate 1000]
        check::eq [probe $p] "type sound frames 48000 gain 1 length 1000" \
            "a ${rate} Hz second becomes 48000 frames at 48 kHz"
    }

    ztcl::audio configure -device offline -rate 44100
    set p [wav::write [file join $::dir rate44k.wav] 1 16 44100 1000]
    check::eq [probe $p] "type sound frames 44100 gain 1 length 1000" \
        "the same second is 44100 frames at 44.1 kHz"
    ztcl::audio configure -device offline -rate 48000
}

# ---------------------------------------------------------------- content

proc test-content {} {
    puts "\n-- the bytes decide, not the name"

    # A WAV named .dat still loads; a CAF named .wav still fails.
    set p [wav::write [file join $::dir wavbytes.dat] 1 16 48000 100]
    check::eq [probe $p] "type sound frames 4800 gain 1 length 100" \
        "a WAV with a .dat name loads"
    set f [open [file join $::dir cafbytes.wav] w]
    fconfigure $f -translation binary
    puts -nonewline $f "caff[binary format i 0][binary format i 0]"
    close $f
    check::fails {ztcl::audio load [file join $::dir cafbytes.wav]} \
        {*not a WAV file*} "a CAF with a .wav name is refused"
}

# ---------------------------------------------------------------- gain

proc test-gain {} {
    puts "\n-- -gain follows the file"

    set p [wav::write [file join $::dir gain.wav] 1 16 48000 100]
    check::eq [probe $p] "type sound frames 4800 gain 1 length 100" \
        "a sound with no -gain is at gain 1"
    if {[catch {ztcl::audio load $p -gain 0.5} id]} {
        check::ok 0 "load FILE -gain 0.5: $id"
    } else {
        check::eq [ztcl::audio info $id] "type sound frames 4800 gain 0.5 length 100" \
            "-gain after the file scales the sound"
        ztcl::audio unload $id
    }
    check::fails {ztcl::audio load $p -gain 1.5} {*gain*} "a gain above 1 is refused"
    check::fails {ztcl::audio load $p -gain -0.1} {*gain*} "a gain below 0 is refused"
    ztcl::audio configure -device offline -rate 48000
}

# ---------------------------------------------------------------- data

proc test-data {} {
    puts "\n-- load -data takes the same bytes"

    set bytes [wav::bytes 2 16 48000 100]
    set id [ztcl::audio load -data $bytes]
    check::eq [ztcl::audio info $id] \
        "type sound frames 4800 gain 1 length 100" "the WAV bytes load from memory"
    ztcl::audio unload $id
    check::fails {ztcl::audio load -data "not a wave"} {*WAV*} \
        "the same bytes are read the same way"
}

# ---------------------------------------------------------------- layers

proc test-layers {} {
    puts "\n-- -layers"

    set a [wav::write [file join $::dir soft.wav] 1 16 48000 50]
    set b [wav::write [file join $::dir hard.wav] 1 16 48000 100]
    set c [wav::write [file join $::dir harder.wav] 1 16 48000 200]

    check::eq [ztcl::audio info [ztcl::audio load -layers [list 1.0 [list $a]]]] \
        "type sound frames 2400 gain 1 length 50" "one layer is one recording"

    set id [ztcl::audio load -layers [list 0.4 [list $a $a] 1.0 [list $b]]]
    check::eq [ztcl::audio info $id] "type sound frames 4800 gain 1 length 100" \
        "two layers report the longest recording"
    ztcl::audio unload $id

    # Three layers, and the recordings of a layer round-robin.
    set id [ztcl::audio load -layers [list 0.4 [list $a] 0.7 [list $b] 1.0 [list $c]]]
    check::eq [ztcl::audio info $id] "type sound frames 9600 gain 1 length 200" \
        "three layers report the longest recording"
    ztcl::audio unload $id

    check::fails {ztcl::audio load -layers {0.5 a.wav 0.5 b.wav}} \
        {*each top gain must be above*} "equal tops are refused"
    check::fails {ztcl::audio load -layers {0.9 a.wav 0.4 b.wav}} \
        {*each top gain must be above*} "descending tops are refused"
    check::fails {ztcl::audio load -layers {0.0 a.wav}} \
        {*each top gain must be above*} "a top of 0 is refused"
    check::fails {ztcl::audio load -layers {1.5 a.wav}} \
        {*layer gain*0 to 1*} "a top above 1 is refused"
}

# ---------------------------------------------------------------- waves

proc test-waves {} {
    puts "\n-- waves are made, not loaded"

    foreach wave {sine square saw noise} {
        set id [ztcl::audio load -wave $wave -length 100]
        check::eq [ztcl::audio info $id] "type sound frames 4800 gain 1 length 100" \
            "a ${wave} wave is 4800 frames long"
        ztcl::audio unload $id
    }

    set id [ztcl::audio load -wave sine -freq 500 -length 250 -attack 10 -decay 20 \
        -sustain 0.5 -release 30 -gain 0.25]
    check::eq [ztcl::audio info $id] "type sound frames 12000 gain 0.25 length 250" \
        "every wave option is accepted"
    ztcl::audio unload $id

    check::fails {ztcl::audio load -wave bogus} {*wave*} "an unknown wave is refused"
}

# ---------------------------------------------------------------- the host
#
# The reference says `-device default` sends a non-WAV file to the host
# decoder (MP3, AAC, CAF, AIFF). Every released beta through beta.16 is
# WAV-only and gives the WAV-only error instead; the decoder is on `main`
# (ztcl#2058, commit bf6fa174d) and will be in the next release. This section
# accepts either behaviour, so it stays green when the release lands, and it
# skips on a machine with no output device.

proc test-host {} {
    puts "\n-- the default host"

    if {[catch {ztcl::audio configure -device default} err]} {
        puts "skip: no default device ($err)"
        return
    }
    set p [wav::write [file join $::dir host.wav] 1 16 48000 100]
    check::eq [probe $p] "type sound frames 4800 gain 1 length 100" \
        "the default host loads a WAV"

    foreach {name head} {
        caf caff
        aiff FORM
        mp3 ID3\x03
        ogg OggS
        m4a "\x00\x00\x00\x20ftyp"
    } {
        set path [file join $::dir "host.$name"]
        set f [open $path w]
        fconfigure $f -translation binary
        puts -nonewline $f "$head[binary format i 0][binary format i 0]"
        close $f
        # A header and zeros: beta.16 gives the WAV-only error, and a build
        # with the host decoder (ztcl#2058) gives its own refusal.
        if {[catch {ztcl::audio load $path} id]} {
            check::ok [expr {$id in {
                "not a WAV file of PCM or float, with 1 or 2 channels"
                "not a WAV file or an audio file that this host decodes"}}] \
                "$name: a stub file is refused \[$id\]"
        } else {
            check::ok [expr {[lindex [ztcl::audio info $id] 3] > 0}] \
                "$name: the host decoder loaded a stub \[[ztcl::audio info $id]\]"
            ztcl::audio unload $id
        }
    }

    # A real sample of the kit, a CAF, against its WAV from convert-samples.sh
    # (build/samples-wav) when that is there.
    set root [file join [file dirname [info script]] .. ..]
    set caf [lindex [lsort [glob -nocomplain \
        -directory [file join $root ClickPocket Sounds Samples] *.caf]] 0]
    set wav [file join $root build samples-wav [file rootname [file tail $caf]].wav]
    if {$caf eq ""} {
        puts "skip: no kit CAF"
    } elseif {[catch {ztcl::audio load $caf} id]} {
        check::ok [expr {$id eq "not a WAV file of PCM or float, with 1 or 2 channels"}] \
            "a kit CAF: refused with the WAV-only error \[$id\]"
        puts "   this build has no host decoder (beta.16 is WAV only;"
        puts "   it is on main as ztcl#2058 and comes in the next release)"
    } elseif {![file exists $wav]} {
        check::ok [expr {[ztcl::audio cget $id -frames] > 0}] \
            "a kit CAF decodes \[[ztcl::audio cget $id -frames] frames\]"
        ztcl::audio unload $id
    } else {
        set w [ztcl::audio load $wav]
        check::eq [ztcl::audio cget $id -frames] [ztcl::audio cget $w -frames] \
            "a kit CAF decodes to the frames of its WAV"
        ztcl::audio unload $id
        ztcl::audio unload $w
    }

    ztcl::audio configure -device offline -rate 48000
}

# ---------------------------------------------------------------- limits
#
# The decoder says "1 or 2 channels" and accepts tags 1 and 3 only, so the
# edges are worth pinning.

proc test-limits {} {
    puts "\n-- what the decoder refuses"

    set p [wav::write [file join $::dir three.wav] 3 16 48000 100]
    check::fails {ztcl::audio load $p} {*1 or 2 channels*} "three channels are refused"

    # An ADPCM tag (2) is not PCM or float.
    set p [file join $::dir adpcm.wav]
    set f [open $p w]
    fconfigure $f -translation binary
    set dataSize 100
    set h "RIFF[binary format i [expr {36 + $dataSize}]]WAVE"
    append h "fmt [binary format i 16][binary format ssiiss \
        2 1 48000 96000 2 16]"
    append h "data[binary format i $dataSize]"
    puts -nonewline $f $h
    puts -nonewline $f [string repeat \x00 $dataSize]
    close $f
    check::fails {ztcl::audio load $p} {*not a WAV file*} "an ADPCM tag is refused"

    # A file that stops in the middle of the data chunk loads the whole frames
    # it does have, and stops there; it does not invent the rest.
    set whole [wav::bytes 1 16 48000 100]
    set half [expr {[string length $whole] / 2}]
    set dataBytes [expr {$half + 1 - 44}]
    set p [file join $::dir short.wav]
    set f [open $p w]
    fconfigure $f -translation binary
    puts -nonewline $f [string range $whole 0 $half]
    close $f
    set frames [expr {$dataBytes / 2}]
    set length [expr {$frames * 1000.0 / 48000}]
    set got [probe $p]
    check::ok [expr {[lindex $got 3] == $frames && abs([lindex $got 7] - $length) < 1e-3}] \
        "a truncated WAV loads only its whole frames \[$got\]"

    check::fails {ztcl::audio load [file join $::dir missing.wav]} {*no such file*} \
        "a missing file says so"
}

# ---------------------------------------------------------------- run

test-pcm
test-rates
test-content
test-gain
test-data
test-layers
test-waves
test-limits
test-host

cleanup
puts "\n[expr {${::check::pass} + ${::check::fail}}] tests, ${::check::fail} failed"
if {${::check::fail}} {
    error "${::check::fail} test(s) failed"
}
