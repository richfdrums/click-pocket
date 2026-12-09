# screen-native-ios-test.tcl -- run the native screen's test in the iOS app.
#
#   ztk --allow audio,event --ios --device "iPhone 17" --yes \
#       prototype/ztk/screen-native-ios-test.tcl \
#       prototype/ztk/screen-native-ios.tcl prototype/ztk/click.tcl
#
# `ztk --ios` takes files after the script, not script arguments, so this
# wrapper supplies the `test` argument that the screen reads.

set argv {test}
source [file join [file dirname [info script]] screen-native-ios.tcl]
