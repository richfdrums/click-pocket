# screen-native-ios-show.tcl -- open the native screen and stay up, for a
# screenshot of the real UIKit views.
#
#   ztk --allow audio,event --ios --device "iPhone 17" --yes \
#       prototype/ztk/screen-native-ios-show.tcl \
#       prototype/ztk/screen-native-ios.tcl prototype/ztk/click.tcl
#
# Then, from another shell: xcrun simctl io booted screenshot native.png

source [file join [file dirname [info script]] screen-native-ios.tcl]
