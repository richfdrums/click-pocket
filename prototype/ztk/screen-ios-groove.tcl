# screen-ios-groove.tcl -- open screen.tcl on the groove surface inside the app.
#
#   ztk --allow audio,event --ios --device "iPhone 17" --yes \
#       prototype/ztk/screen-ios-groove.tcl \
#       prototype/ztk/screen.tcl prototype/ztk/click.tcl prototype/ztk/groove.tcl
#
# `ztk --ios` takes files after the script, not script arguments, so this
# wrapper supplies the `groove` argument that screen.tcl reads.

set argv {groove}
source [file join [file dirname [info script]] screen.tcl]
