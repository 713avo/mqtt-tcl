# pkgIndex.tcl - Package index for mqtt
#
# This file is generated to enable 'package require mqtt'
#
# Usage:
#   # Add the parent directory to auto_path
#   lappend auto_path /path/to/mqtt-tcl
#   package require mqtt
#
# Or set TCLLIBPATH environment variable:
#   export TCLLIBPATH="/path/to/mqtt-tcl"

package ifneeded mqtt 1.0 [list apply {{dir} {
    source [file join $dir mqtt_protocol.tcl]
    source [file join $dir mqtt_connection.tcl]
    source [file join $dir mqtt.tcl]
    package provide mqtt 1.0
}} $dir]

package ifneeded mqtt::protocol 1.0 [list source [file join $dir mqtt_protocol.tcl]]
package ifneeded mqtt::connection 1.0 [list source [file join $dir mqtt_connection.tcl]]
