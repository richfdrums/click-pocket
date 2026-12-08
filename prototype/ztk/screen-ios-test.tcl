# screen-ios-test.tcl -- run screen.tcl's smoke test inside the iOS app.
#
#   ztk --allow audio,event --ios --device "iPhone 17" --yes \
#       prototype/ztk/screen-ios-test.tcl \
#       prototype/ztk/screen.tcl prototype/ztk/click.tcl
#
# `ztk --ios` takes files after the script, not script arguments, so this
# wrapper supplies the `test` argument that screen.tcl reads.

set argv {test}
source [file join [file dirname [info script]] screen.tcl]
