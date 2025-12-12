# mqtt_connection.tcl - MQTT Connection Management (TCP/SSL)

package provide mqtt_connection 1.0
package require Tcl 8.6

namespace eval ::mqtt::connection {
    variable connections
    array set connections {}

    # Connection states
    variable STATE_DISCONNECTED 0
    variable STATE_CONNECTING   1
    variable STATE_CONNECTED    2

    # Create a new connection object
    proc create {id} {
        variable connections

        set connections($id) [dict create \
            socket          "" \
            state           0 \
            host            "localhost" \
            port            1883 \
            ssl             0 \
            ssl_cafile      "" \
            ssl_cadir       "" \
            ssl_certfile    "" \
            ssl_keyfile     "" \
            ssl_password    "" \
            ssl_require     1 \
            ssl_alpn        {} \
            ssl_servername  "" \
            timeout         30000 \
            read_buffer     "" \
            on_data         "" \
            on_connect      "" \
            on_disconnect   "" \
            on_error        "" \
        ]

        return $id
    }

    # Configure connection options
    proc configure {id args} {
        variable connections

        if {![info exists connections($id)]} {
            error "Unknown connection: $id"
        }

        foreach {opt value} $args {
            set opt [string trimleft $opt -]
            switch -exact $opt {
                host - port - ssl - timeout -
                ssl_cafile - ssl_cadir - ssl_certfile - ssl_keyfile -
                ssl_password - ssl_require - ssl_alpn - ssl_servername -
                on_data - on_connect - on_disconnect - on_error {
                    dict set connections($id) $opt $value
                }
                default {
                    error "Unknown option: -$opt"
                }
            }
        }
    }

    # Get connection option
    proc cget {id opt} {
        variable connections

        if {![info exists connections($id)]} {
            error "Unknown connection: $id"
        }

        set opt [string trimleft $opt -]
        return [dict get $connections($id) $opt]
    }

    # Open connection
    proc open {id} {
        variable connections
        variable STATE_CONNECTING
        variable STATE_CONNECTED

        if {![info exists connections($id)]} {
            error "Unknown connection: $id"
        }

        set conn $connections($id)
        set host [dict get $conn host]
        set port [dict get $conn port]
        set use_ssl [dict get $conn ssl]

        dict set connections($id) state $STATE_CONNECTING

        # Create socket
        if {[catch {
            if {$use_ssl} {
                set sock [open_ssl_socket $id $host $port]
            } else {
                set sock [socket -async $host $port]
            }
        } err]} {
            dict set connections($id) state 0
            invoke_callback $id on_error $err
            return 0
        }

        dict set connections($id) socket $sock

        # Configure socket
        fconfigure $sock -translation binary -buffering full -blocking 0

        # Set up event handlers
        fileevent $sock writable [list ::mqtt::connection::on_writable $id]
        fileevent $sock readable [list ::mqtt::connection::on_readable $id]

        return 1
    }

    # Open SSL socket
    proc open_ssl_socket {id host port} {
        variable connections

        # Load TLS package
        package require tls

        set conn $connections($id)

        # Build TLS options
        set tls_opts [list -async]

        # CA certificate
        set cafile [dict get $conn ssl_cafile]
        if {$cafile ne ""} {
            lappend tls_opts -cafile $cafile
        }

        set cadir [dict get $conn ssl_cadir]
        if {$cadir ne ""} {
            lappend tls_opts -cadir $cadir
        }

        # Client certificate
        set certfile [dict get $conn ssl_certfile]
        if {$certfile ne ""} {
            lappend tls_opts -certfile $certfile
        }

        # Client key
        set keyfile [dict get $conn ssl_keyfile]
        if {$keyfile ne ""} {
            lappend tls_opts -keyfile $keyfile
        }

        # Key password
        set password [dict get $conn ssl_password]
        if {$password ne ""} {
            lappend tls_opts -password [list apply {{pw} {return $pw}} $password]
        }

        # SSL verification
        if {[dict get $conn ssl_require]} {
            lappend tls_opts -require 1 -ssl3 0 -tls1 1 -tls1.1 1 -tls1.2 1
        } else {
            lappend tls_opts -require 0
        }

        # ALPN
        set alpn [dict get $conn ssl_alpn]
        if {[llength $alpn] > 0} {
            lappend tls_opts -alpn $alpn
        }

        # Server name for SNI
        set servername [dict get $conn ssl_servername]
        if {$servername eq ""} {
            set servername $host
        }
        lappend tls_opts -servername $servername

        # Create TLS socket
        return [tls::socket {*}$tls_opts $host $port]
    }

    # Writable event handler
    proc on_writable {id} {
        variable connections
        variable STATE_CONNECTED

        if {![info exists connections($id)]} {
            return
        }

        set sock [dict get $connections($id) socket]

        # Check for connection errors
        if {[catch {fconfigure $sock -error} err] || $err ne ""} {
            if {$err eq ""} {
                set err "Connection failed"
            }
            close_internal $id
            invoke_callback $id on_error $err
            return
        }

        # Connection established
        dict set connections($id) state $STATE_CONNECTED

        # Remove writable handler (we only needed it for async connect)
        fileevent $sock writable {}

        # Invoke connect callback
        invoke_callback $id on_connect
    }

    # Readable event handler
    proc on_readable {id} {
        variable connections

        if {![info exists connections($id)]} {
            return
        }

        set sock [dict get $connections($id) socket]

        if {[eof $sock]} {
            close_internal $id
            invoke_callback $id on_disconnect "Connection closed by peer"
            return
        }

        # Read available data
        if {[catch {read $sock} data]} {
            close_internal $id
            invoke_callback $id on_error $data
            return
        }

        if {$data eq ""} {
            return
        }

        # Append to buffer
        set buffer [dict get $connections($id) read_buffer]
        append buffer $data
        dict set connections($id) read_buffer $buffer

        # Invoke data callback
        invoke_callback $id on_data
    }

    # Send data
    proc send {id data} {
        variable connections
        variable STATE_CONNECTED

        if {![info exists connections($id)]} {
            error "Unknown connection: $id"
        }

        if {[dict get $connections($id) state] != $STATE_CONNECTED} {
            error "Not connected"
        }

        set sock [dict get $connections($id) socket]

        if {[catch {
            puts -nonewline $sock $data
            flush $sock
        } err]} {
            close_internal $id
            invoke_callback $id on_error $err
            return 0
        }

        return 1
    }

    # Read data from buffer
    proc read_buffer {id {length -1}} {
        variable connections

        if {![info exists connections($id)]} {
            error "Unknown connection: $id"
        }

        set buffer [dict get $connections($id) read_buffer]

        if {$length < 0} {
            dict set connections($id) read_buffer ""
            return $buffer
        }

        if {[string length $buffer] < $length} {
            return ""
        }

        set data [string range $buffer 0 [expr {$length - 1}]]
        set remaining [string range $buffer $length end]
        dict set connections($id) read_buffer $remaining

        return $data
    }

    # Peek at buffer without consuming
    proc peek_buffer {id {length -1}} {
        variable connections

        if {![info exists connections($id)]} {
            error "Unknown connection: $id"
        }

        set buffer [dict get $connections($id) read_buffer]

        if {$length < 0} {
            return $buffer
        }

        return [string range $buffer 0 [expr {$length - 1}]]
    }

    # Get buffer length
    proc buffer_length {id} {
        variable connections

        if {![info exists connections($id)]} {
            return 0
        }

        return [string length [dict get $connections($id) read_buffer]]
    }

    # Close connection
    proc close {id} {
        close_internal $id
        invoke_callback $id on_disconnect "Connection closed"
    }

    # Internal close (without callback)
    proc close_internal {id} {
        variable connections
        variable STATE_DISCONNECTED

        if {![info exists connections($id)]} {
            return
        }

        set sock [dict get $connections($id) socket]

        if {$sock ne ""} {
            catch {fileevent $sock readable {}}
            catch {fileevent $sock writable {}}
            catch {::close $sock}
        }

        dict set connections($id) socket ""
        dict set connections($id) state $STATE_DISCONNECTED
        dict set connections($id) read_buffer ""
    }

    # Destroy connection object
    proc destroy {id} {
        variable connections

        close_internal $id

        if {[info exists connections($id)]} {
            unset connections($id)
        }
    }

    # Check if connected
    proc is_connected {id} {
        variable connections
        variable STATE_CONNECTED

        if {![info exists connections($id)]} {
            return 0
        }

        return [expr {[dict get $connections($id) state] == $STATE_CONNECTED}]
    }

    # Invoke callback
    proc invoke_callback {id callback args} {
        variable connections

        if {![info exists connections($id)]} {
            return
        }

        set cb [dict get $connections($id) $callback]
        if {$cb ne ""} {
            if {[catch {uplevel #0 $cb $args} err]} {
                puts stderr "MQTT callback error ($callback): $err"
            }
        }
    }
}
