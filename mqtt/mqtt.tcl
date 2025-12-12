# mqtt.tcl - MQTT Client Library for TCL
# Supports MQTT 3.1.1 and MQTT 5.0 with SSL/TLS
#
# Copyright (c) 2024
# License: MIT
#
# Usage:
#   package require mqtt
#   set client [mqtt::new]
#   mqtt::configure $client -host "broker.example.com"
#   mqtt::connect $client

package require Tcl 8.6

namespace eval ::mqtt {
    variable clients
    array set clients {}

    variable client_counter 0

    # Client states
    variable STATE_DISCONNECTED     0
    variable STATE_CONNECTING       1
    variable STATE_CONNECTED        2
    variable STATE_DISCONNECTING    3

    # Create a new MQTT client
    proc new {args} {
        variable clients
        variable client_counter

        incr client_counter
        set id "mqtt_client_$client_counter"

        # Initialize client state
        set clients($id) [dict create \
            state               0 \
            connection_id       "" \
            protocol_version    4 \
            client_id           "" \
            host                "localhost" \
            port                1883 \
            ssl                 0 \
            ssl_cafile          "" \
            ssl_cadir           "" \
            ssl_certfile        "" \
            ssl_keyfile         "" \
            ssl_password        "" \
            ssl_require         1 \
            ssl_servername      "" \
            username            "" \
            password            "" \
            clean_session       1 \
            keep_alive          60 \
            will_topic          "" \
            will_message        "" \
            will_qos            0 \
            will_retain         0 \
            will_properties     {} \
            connect_properties  {} \
            auto_reconnect      0 \
            reconnect_delay     5000 \
            packet_id           0 \
            subscriptions       {} \
            pending_acks        {} \
            ping_timer          "" \
            reconnect_timer     "" \
            on_connect          "" \
            on_disconnect       "" \
            on_message          "" \
            on_error            "" \
        ]

        # Apply initial configuration
        if {[llength $args] > 0} {
            configure $id {*}$args
        }

        return $id
    }

    # Configure client options
    proc configure {id args} {
        variable clients

        if {![info exists clients($id)]} {
            error "Unknown MQTT client: $id"
        }

        foreach {opt value} $args {
            set opt [string trimleft $opt -]
            switch -exact $opt {
                host - port - ssl - protocol_version -
                ssl_cafile - ssl_cadir - ssl_certfile - ssl_keyfile -
                ssl_password - ssl_require - ssl_servername -
                username - password - client_id -
                clean_session - keep_alive -
                will_topic - will_message - will_qos - will_retain - will_properties -
                connect_properties - auto_reconnect - reconnect_delay -
                on_connect - on_disconnect - on_message - on_error {
                    dict set clients($id) $opt $value
                }
                default {
                    error "Unknown option: -$opt"
                }
            }
        }
    }

    # Get client option
    proc cget {id opt} {
        variable clients

        if {![info exists clients($id)]} {
            error "Unknown MQTT client: $id"
        }

        set opt [string trimleft $opt -]
        return [dict get $clients($id) $opt]
    }

    # Connect to broker
    proc connect {id args} {
        variable clients
        variable STATE_CONNECTING

        if {![info exists clients($id)]} {
            error "Unknown MQTT client: $id"
        }

        # Apply any additional options
        if {[llength $args] > 0} {
            configure $id {*}$args
        }

        set client $clients($id)

        # Generate client ID if not set
        if {[dict get $client client_id] eq ""} {
            dict set clients($id) client_id "tcl_mqtt_[clock milliseconds]"
        }

        # Create connection
        set conn_id "${id}_conn"
        ::mqtt::connection::create $conn_id

        # Configure connection
        ::mqtt::connection::configure $conn_id \
            -host [dict get $client host] \
            -port [dict get $client port] \
            -ssl [dict get $client ssl] \
            -ssl_cafile [dict get $client ssl_cafile] \
            -ssl_cadir [dict get $client ssl_cadir] \
            -ssl_certfile [dict get $client ssl_certfile] \
            -ssl_keyfile [dict get $client ssl_keyfile] \
            -ssl_password [dict get $client ssl_password] \
            -ssl_require [dict get $client ssl_require] \
            -ssl_servername [dict get $client ssl_servername] \
            -on_connect [list ::mqtt::on_tcp_connect $id] \
            -on_data [list ::mqtt::on_tcp_data $id] \
            -on_disconnect [list ::mqtt::on_tcp_disconnect $id] \
            -on_error [list ::mqtt::on_tcp_error $id]

        dict set clients($id) connection_id $conn_id
        dict set clients($id) state $STATE_CONNECTING

        # Open connection
        ::mqtt::connection::open $conn_id
    }

    # TCP connection established - send CONNECT packet
    proc on_tcp_connect {id} {
        variable clients

        if {![info exists clients($id)]} {
            return
        }

        set client $clients($id)
        set conn_id [dict get $client connection_id]
        set protocol_version [dict get $client protocol_version]

        # Build CONNECT packet
        set connect_opts [list \
            client_id       [dict get $client client_id] \
            clean_session   [dict get $client clean_session] \
            keep_alive      [dict get $client keep_alive] \
            username        [dict get $client username] \
            password        [dict get $client password] \
            will_topic      [dict get $client will_topic] \
            will_message    [dict get $client will_message] \
            will_qos        [dict get $client will_qos] \
            will_retain     [dict get $client will_retain] \
            protocol_version $protocol_version \
        ]

        if {$protocol_version == 5} {
            lappend connect_opts properties [dict get $client connect_properties]
        }

        set packet [::mqtt::protocol::build_connect {*}$connect_opts]

        # Send CONNECT
        ::mqtt::connection::send $conn_id $packet
    }

    # TCP data received
    proc on_tcp_data {id} {
        variable clients

        if {![info exists clients($id)]} {
            return
        }

        set conn_id [dict get $clients($id) connection_id]

        # Process all complete packets in buffer
        while {[::mqtt::connection::buffer_length $conn_id] >= 2} {
            # Peek at header to determine packet length
            set header [::mqtt::connection::peek_buffer $conn_id 5]

            if {[string length $header] < 2} {
                break
            }

            # Try to get packet length
            if {[catch {::mqtt::protocol::get_packet_length $header} packet_len]} {
                break
            }

            # Check if we have complete packet
            if {[::mqtt::connection::buffer_length $conn_id] < $packet_len} {
                break
            }

            # Read complete packet
            set packet [::mqtt::connection::read_buffer $conn_id $packet_len]

            # Process packet
            process_packet $id $packet
        }
    }

    # Process received packet
    proc process_packet {id packet} {
        variable clients
        variable STATE_CONNECTED
        variable STATE_DISCONNECTED

        if {![info exists clients($id)]} {
            return
        }

        set client $clients($id)
        set protocol_version [dict get $client protocol_version]
        set packet_type [::mqtt::protocol::get_packet_type $packet]

        switch -exact $packet_type {
            2 { ;# CONNACK
                set connack [::mqtt::protocol::parse_connack $packet $protocol_version]
                set reason_code [dict get $connack reason_code]

                if {$reason_code == 0} {
                    dict set clients($id) state $STATE_CONNECTED

                    # Start keep-alive timer
                    start_keepalive $id

                    # Resubscribe if session not present and we have subscriptions
                    if {![dict get $connack session_present]} {
                        resubscribe $id
                    }

                    # Invoke connect callback
                    invoke_callback $id on_connect $connack
                } else {
                    dict set clients($id) state $STATE_DISCONNECTED
                    set error_msg "Connection refused: $reason_code"
                    invoke_callback $id on_error $error_msg
                }
            }
            3 { ;# PUBLISH
                set publish [::mqtt::protocol::parse_publish $packet $protocol_version]
                handle_publish $id $publish
            }
            4 { ;# PUBACK
                set puback [::mqtt::protocol::parse_pubresponse $packet $protocol_version]
                handle_puback $id $puback
            }
            5 { ;# PUBREC
                set pubrec [::mqtt::protocol::parse_pubresponse $packet $protocol_version]
                handle_pubrec $id $pubrec
            }
            6 { ;# PUBREL
                set pubrel [::mqtt::protocol::parse_pubresponse $packet $protocol_version]
                handle_pubrel $id $pubrel
            }
            7 { ;# PUBCOMP
                set pubcomp [::mqtt::protocol::parse_pubresponse $packet $protocol_version]
                handle_pubcomp $id $pubcomp
            }
            9 { ;# SUBACK
                set suback [::mqtt::protocol::parse_suback $packet $protocol_version]
                handle_suback $id $suback
            }
            11 { ;# UNSUBACK
                set unsuback [::mqtt::protocol::parse_unsuback $packet $protocol_version]
                handle_unsuback $id $unsuback
            }
            13 { ;# PINGRESP
                # Keep-alive acknowledged
            }
            14 { ;# DISCONNECT (MQTT 5.0)
                if {$protocol_version == 5} {
                    handle_server_disconnect $id $packet
                }
            }
        }
    }

    # Handle incoming PUBLISH
    proc handle_publish {id publish} {
        variable clients

        set qos [dict get $publish qos]
        set topic [dict get $publish topic]
        set message [dict get $publish message]
        set retain [dict get $publish retain]
        set packet_id [dict get $publish packet_id]
        set properties [dict get $publish properties]

        set protocol_version [dict get $clients($id) protocol_version]
        set conn_id [dict get $clients($id) connection_id]

        # Send acknowledgment based on QoS
        if {$qos == 1} {
            set puback [::mqtt::protocol::build_pubresponse PUBACK $packet_id \
                protocol_version $protocol_version]
            ::mqtt::connection::send $conn_id $puback
        } elseif {$qos == 2} {
            # Store packet ID for QoS 2 flow
            dict set clients($id) pending_acks $packet_id [dict create \
                type "PUBREC" \
                publish $publish]

            set pubrec [::mqtt::protocol::build_pubresponse PUBREC $packet_id \
                protocol_version $protocol_version]
            ::mqtt::connection::send $conn_id $pubrec
        }

        # Find matching subscription callback
        set subscriptions [dict get $clients($id) subscriptions]
        dict for {filter sub_info} $subscriptions {
            if {[topic_matches $filter $topic]} {
                set callback [dict get $sub_info callback]
                if {$callback ne ""} {
                    if {[catch {
                        uplevel #0 $callback [list $topic $message $qos $retain $properties]
                    } err]} {
                        puts stderr "MQTT message callback error: $err"
                    }
                }
            }
        }

        # Invoke general message callback
        invoke_callback $id on_message $topic $message $qos $retain $properties
    }

    # Handle PUBACK (QoS 1 complete)
    proc handle_puback {id puback} {
        variable clients

        set packet_id [dict get $puback packet_id]
        set pending [dict get $clients($id) pending_acks]

        if {[dict exists $pending $packet_id]} {
            set ack_info [dict get $pending $packet_id]
            if {[dict exists $ack_info callback]} {
                set cb [dict get $ack_info callback]
                if {$cb ne ""} {
                    catch {uplevel #0 $cb [list $puback]}
                }
            }
            dict unset pending $packet_id
            dict set clients($id) pending_acks $pending
        }
    }

    # Handle PUBREC (QoS 2 step 2)
    proc handle_pubrec {id pubrec} {
        variable clients

        set packet_id [dict get $pubrec packet_id]
        set conn_id [dict get $clients($id) connection_id]
        set protocol_version [dict get $clients($id) protocol_version]

        # Send PUBREL
        set pubrel [::mqtt::protocol::build_pubresponse PUBREL $packet_id \
            protocol_version $protocol_version]
        ::mqtt::connection::send $conn_id $pubrel
    }

    # Handle PUBREL (QoS 2 step 3 - from server)
    proc handle_pubrel {id pubrel} {
        variable clients

        set packet_id [dict get $pubrel packet_id]
        set conn_id [dict get $clients($id) connection_id]
        set protocol_version [dict get $clients($id) protocol_version]

        # Send PUBCOMP
        set pubcomp [::mqtt::protocol::build_pubresponse PUBCOMP $packet_id \
            protocol_version $protocol_version]
        ::mqtt::connection::send $conn_id $pubcomp

        # Remove from pending
        set pending [dict get $clients($id) pending_acks]
        if {[dict exists $pending $packet_id]} {
            dict unset pending $packet_id
            dict set clients($id) pending_acks $pending
        }
    }

    # Handle PUBCOMP (QoS 2 complete)
    proc handle_pubcomp {id pubcomp} {
        variable clients

        set packet_id [dict get $pubcomp packet_id]
        set pending [dict get $clients($id) pending_acks]

        if {[dict exists $pending $packet_id]} {
            set ack_info [dict get $pending $packet_id]
            if {[dict exists $ack_info callback]} {
                set cb [dict get $ack_info callback]
                if {$cb ne ""} {
                    catch {uplevel #0 $cb [list $pubcomp]}
                }
            }
            dict unset pending $packet_id
            dict set clients($id) pending_acks $pending
        }
    }

    # Handle SUBACK
    proc handle_suback {id suback} {
        variable clients

        set packet_id [dict get $suback packet_id]
        set pending [dict get $clients($id) pending_acks]

        if {[dict exists $pending $packet_id]} {
            set ack_info [dict get $pending $packet_id]
            if {[dict exists $ack_info callback]} {
                set cb [dict get $ack_info callback]
                if {$cb ne ""} {
                    catch {uplevel #0 $cb [list $suback]}
                }
            }
            dict unset pending $packet_id
            dict set clients($id) pending_acks $pending
        }
    }

    # Handle UNSUBACK
    proc handle_unsuback {id unsuback} {
        variable clients

        set packet_id [dict get $unsuback packet_id]
        set pending [dict get $clients($id) pending_acks]

        if {[dict exists $pending $packet_id]} {
            set ack_info [dict get $pending $packet_id]

            # Remove subscriptions
            if {[dict exists $ack_info topics]} {
                set subs [dict get $clients($id) subscriptions]
                foreach topic [dict get $ack_info topics] {
                    if {[dict exists $subs $topic]} {
                        dict unset subs $topic
                    }
                }
                dict set clients($id) subscriptions $subs
            }

            if {[dict exists $ack_info callback]} {
                set cb [dict get $ack_info callback]
                if {$cb ne ""} {
                    catch {uplevel #0 $cb [list $unsuback]}
                }
            }
            dict unset pending $packet_id
            dict set clients($id) pending_acks $pending
        }
    }

    # Handle server DISCONNECT (MQTT 5.0)
    proc handle_server_disconnect {id packet} {
        variable clients
        variable STATE_DISCONNECTED

        # Parse reason code
        set offset 2
        binary scan $packet "@${offset}c" reason_code
        set reason_code [expr {$reason_code & 0xFF}]

        dict set clients($id) state $STATE_DISCONNECTED
        stop_keepalive $id

        set conn_id [dict get $clients($id) connection_id]
        ::mqtt::connection::close $conn_id

        invoke_callback $id on_disconnect "Server disconnected: reason $reason_code"
    }

    # TCP disconnection handler
    proc on_tcp_disconnect {id reason} {
        variable clients
        variable STATE_DISCONNECTED

        if {![info exists clients($id)]} {
            return
        }

        dict set clients($id) state $STATE_DISCONNECTED
        stop_keepalive $id

        invoke_callback $id on_disconnect $reason

        # Auto-reconnect if enabled
        if {[dict get $clients($id) auto_reconnect]} {
            schedule_reconnect $id
        }
    }

    # TCP error handler
    proc on_tcp_error {id error} {
        variable clients
        variable STATE_DISCONNECTED

        if {![info exists clients($id)]} {
            return
        }

        dict set clients($id) state $STATE_DISCONNECTED
        stop_keepalive $id

        invoke_callback $id on_error $error

        # Auto-reconnect if enabled
        if {[dict get $clients($id) auto_reconnect]} {
            schedule_reconnect $id
        }
    }

    # Publish a message
    proc publish {id topic message args} {
        variable clients
        variable STATE_CONNECTED

        if {![info exists clients($id)]} {
            error "Unknown MQTT client: $id"
        }

        if {[dict get $clients($id) state] != $STATE_CONNECTED} {
            error "Not connected"
        }

        # Default options
        array set opts {
            qos         0
            retain      0
            callback    ""
            properties  {}
        }
        array set opts $args

        set protocol_version [dict get $clients($id) protocol_version]
        set conn_id [dict get $clients($id) connection_id]

        # Get packet ID for QoS > 0
        set packet_id 0
        if {$opts(qos) > 0} {
            set packet_id [next_packet_id $id]
        }

        # Build PUBLISH packet
        set packet [::mqtt::protocol::build_publish $topic $message \
            qos $opts(qos) \
            retain $opts(retain) \
            packet_id $packet_id \
            protocol_version $protocol_version \
            properties $opts(properties)]

        # Store pending ack for QoS > 0
        if {$opts(qos) > 0} {
            set pending [dict get $clients($id) pending_acks]
            dict set pending $packet_id [dict create \
                type "PUBLISH" \
                qos $opts(qos) \
                callback $opts(callback)]
            dict set clients($id) pending_acks $pending
        }

        # Send packet
        ::mqtt::connection::send $conn_id $packet

        return $packet_id
    }

    # Subscribe to topic(s)
    proc subscribe {id topic callback args} {
        variable clients
        variable STATE_CONNECTED

        if {![info exists clients($id)]} {
            error "Unknown MQTT client: $id"
        }

        if {[dict get $clients($id) state] != $STATE_CONNECTED} {
            error "Not connected"
        }

        # Default options
        array set opts {
            qos         0
            ack_callback ""
            properties  {}
        }
        array set opts $args

        set protocol_version [dict get $clients($id) protocol_version]
        set conn_id [dict get $clients($id) connection_id]

        # Handle single topic or list of topics
        if {[llength $topic] == 1} {
            set subscriptions [list $topic $opts(qos)]
        } else {
            set subscriptions {}
            foreach t $topic {
                lappend subscriptions $t $opts(qos)
            }
        }

        # Get packet ID
        set packet_id [next_packet_id $id]

        # Build SUBSCRIBE packet
        set packet [::mqtt::protocol::build_subscribe $packet_id $subscriptions \
            protocol_version $protocol_version \
            properties $opts(properties)]

        # Store subscription info
        set subs [dict get $clients($id) subscriptions]
        foreach {t q} $subscriptions {
            dict set subs $t [dict create qos $q callback $callback]
        }
        dict set clients($id) subscriptions $subs

        # Store pending ack
        set pending [dict get $clients($id) pending_acks]
        dict set pending $packet_id [dict create \
            type "SUBSCRIBE" \
            topics [dict keys $subscriptions] \
            callback $opts(ack_callback)]
        dict set clients($id) pending_acks $pending

        # Send packet
        ::mqtt::connection::send $conn_id $packet

        return $packet_id
    }

    # Unsubscribe from topic(s)
    proc unsubscribe {id topics args} {
        variable clients
        variable STATE_CONNECTED

        if {![info exists clients($id)]} {
            error "Unknown MQTT client: $id"
        }

        if {[dict get $clients($id) state] != $STATE_CONNECTED} {
            error "Not connected"
        }

        # Default options
        array set opts {
            callback    ""
            properties  {}
        }
        array set opts $args

        set protocol_version [dict get $clients($id) protocol_version]
        set conn_id [dict get $clients($id) connection_id]

        # Ensure topics is a list
        if {[llength $topics] == 1} {
            set topics [list $topics]
        }

        # Get packet ID
        set packet_id [next_packet_id $id]

        # Build UNSUBSCRIBE packet
        set packet [::mqtt::protocol::build_unsubscribe $packet_id $topics \
            protocol_version $protocol_version \
            properties $opts(properties)]

        # Store pending ack
        set pending [dict get $clients($id) pending_acks]
        dict set pending $packet_id [dict create \
            type "UNSUBSCRIBE" \
            topics $topics \
            callback $opts(callback)]
        dict set clients($id) pending_acks $pending

        # Send packet
        ::mqtt::connection::send $conn_id $packet

        return $packet_id
    }

    # Disconnect from broker
    proc disconnect {id args} {
        variable clients
        variable STATE_DISCONNECTING
        variable STATE_DISCONNECTED

        if {![info exists clients($id)]} {
            error "Unknown MQTT client: $id"
        }

        # Default options
        array set opts {
            reason_code 0
            properties  {}
        }
        array set opts $args

        dict set clients($id) state $STATE_DISCONNECTING

        # Stop keep-alive
        stop_keepalive $id

        # Cancel reconnect timer
        cancel_reconnect $id

        set conn_id [dict get $clients($id) connection_id]

        if {[::mqtt::connection::is_connected $conn_id]} {
            set protocol_version [dict get $clients($id) protocol_version]

            # Build DISCONNECT packet
            set packet [::mqtt::protocol::build_disconnect \
                reason_code $opts(reason_code) \
                protocol_version $protocol_version \
                properties $opts(properties)]

            # Send DISCONNECT
            catch {::mqtt::connection::send $conn_id $packet}
        }

        # Close connection
        ::mqtt::connection::close $conn_id

        dict set clients($id) state $STATE_DISCONNECTED
    }

    # Destroy client
    proc destroy {id} {
        variable clients

        if {![info exists clients($id)]} {
            return
        }

        # Disconnect if connected
        catch {disconnect $id}

        # Destroy connection
        set conn_id [dict get $clients($id) connection_id]
        if {$conn_id ne ""} {
            ::mqtt::connection::destroy $conn_id
        }

        # Remove client
        unset clients($id)
    }

    # Check if connected
    proc is_connected {id} {
        variable clients
        variable STATE_CONNECTED

        if {![info exists clients($id)]} {
            return 0
        }

        return [expr {[dict get $clients($id) state] == $STATE_CONNECTED}]
    }

    # Get next packet ID
    proc next_packet_id {id} {
        variable clients

        set packet_id [dict get $clients($id) packet_id]
        incr packet_id
        if {$packet_id > 65535} {
            set packet_id 1
        }
        dict set clients($id) packet_id $packet_id

        return $packet_id
    }

    # Start keep-alive timer
    proc start_keepalive {id} {
        variable clients

        set keep_alive [dict get $clients($id) keep_alive]
        if {$keep_alive > 0} {
            # Send ping at half the keep-alive interval
            set interval [expr {$keep_alive * 500}]
            set timer [after $interval [list ::mqtt::send_ping $id]]
            dict set clients($id) ping_timer $timer
        }
    }

    # Stop keep-alive timer
    proc stop_keepalive {id} {
        variable clients

        if {![info exists clients($id)]} {
            return
        }

        set timer [dict get $clients($id) ping_timer]
        if {$timer ne ""} {
            after cancel $timer
            dict set clients($id) ping_timer ""
        }
    }

    # Send PINGREQ
    proc send_ping {id} {
        variable clients
        variable STATE_CONNECTED

        if {![info exists clients($id)]} {
            return
        }

        if {[dict get $clients($id) state] != $STATE_CONNECTED} {
            return
        }

        set conn_id [dict get $clients($id) connection_id]

        if {[::mqtt::connection::is_connected $conn_id]} {
            set packet [::mqtt::protocol::build_pingreq]
            catch {::mqtt::connection::send $conn_id $packet}
        }

        # Schedule next ping
        start_keepalive $id
    }

    # Schedule reconnection
    proc schedule_reconnect {id} {
        variable clients

        if {![info exists clients($id)]} {
            return
        }

        set delay [dict get $clients($id) reconnect_delay]
        set timer [after $delay [list ::mqtt::do_reconnect $id]]
        dict set clients($id) reconnect_timer $timer
    }

    # Cancel reconnection
    proc cancel_reconnect {id} {
        variable clients

        if {![info exists clients($id)]} {
            return
        }

        set timer [dict get $clients($id) reconnect_timer]
        if {$timer ne ""} {
            after cancel $timer
            dict set clients($id) reconnect_timer ""
        }
    }

    # Perform reconnection
    proc do_reconnect {id} {
        variable clients

        if {![info exists clients($id)]} {
            return
        }

        dict set clients($id) reconnect_timer ""

        # Destroy old connection
        set conn_id [dict get $clients($id) connection_id]
        if {$conn_id ne ""} {
            catch {::mqtt::connection::destroy $conn_id}
        }

        # Reconnect
        connect $id
    }

    # Resubscribe to all topics (after reconnect with clean session)
    proc resubscribe {id} {
        variable clients

        set subs [dict get $clients($id) subscriptions]
        if {[dict size $subs] == 0} {
            return
        }

        set protocol_version [dict get $clients($id) protocol_version]
        set conn_id [dict get $clients($id) connection_id]

        dict for {topic sub_info} $subs {
            set qos [dict get $sub_info qos]
            set packet_id [next_packet_id $id]

            set packet [::mqtt::protocol::build_subscribe $packet_id [list $topic $qos] \
                protocol_version $protocol_version]

            ::mqtt::connection::send $conn_id $packet
        }
    }

    # Check if topic matches filter (with wildcards)
    proc topic_matches {filter topic} {
        set filter_parts [split $filter /]
        set topic_parts [split $topic /]

        set fi 0
        set ti 0
        set filter_len [llength $filter_parts]
        set topic_len [llength $topic_parts]

        while {$fi < $filter_len && $ti < $topic_len} {
            set fp [lindex $filter_parts $fi]
            set tp [lindex $topic_parts $ti]

            if {$fp eq "#"} {
                # Multi-level wildcard - matches everything from here
                return 1
            } elseif {$fp eq "+"} {
                # Single-level wildcard - matches any single level
                incr fi
                incr ti
            } elseif {$fp eq $tp} {
                incr fi
                incr ti
            } else {
                return 0
            }
        }

        # Check if we consumed all parts
        if {$fi == $filter_len && $ti == $topic_len} {
            return 1
        }

        # Handle trailing # wildcard
        if {$fi == $filter_len - 1 && [lindex $filter_parts $fi] eq "#"} {
            return 1
        }

        return 0
    }

    # Invoke callback
    proc invoke_callback {id callback args} {
        variable clients

        if {![info exists clients($id)]} {
            return
        }

        set cb [dict get $clients($id) $callback]
        if {$cb ne ""} {
            if {[catch {uplevel #0 $cb $args} err]} {
                puts stderr "MQTT callback error ($callback): $err"
            }
        }
    }
}
