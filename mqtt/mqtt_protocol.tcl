# mqtt_protocol.tcl - MQTT Protocol Encoding/Decoding
# Supports MQTT 3.1.1 and MQTT 5.0

package provide mqtt_protocol 1.0

namespace eval ::mqtt::protocol {
    # MQTT Control Packet Types
    variable PACKET_TYPES
    array set PACKET_TYPES {
        CONNECT     1
        CONNACK     2
        PUBLISH     3
        PUBACK      4
        PUBREC      5
        PUBREL      6
        PUBCOMP     7
        SUBSCRIBE   8
        SUBACK      9
        UNSUBSCRIBE 10
        UNSUBACK    11
        PINGREQ     12
        PINGRESP    13
        DISCONNECT  14
        AUTH        15
    }

    # MQTT 5.0 Property Identifiers
    variable PROPERTIES
    array set PROPERTIES {
        PAYLOAD_FORMAT_INDICATOR          0x01
        MESSAGE_EXPIRY_INTERVAL           0x02
        CONTENT_TYPE                      0x03
        RESPONSE_TOPIC                    0x08
        CORRELATION_DATA                  0x09
        SUBSCRIPTION_IDENTIFIER           0x0B
        SESSION_EXPIRY_INTERVAL           0x11
        ASSIGNED_CLIENT_IDENTIFIER        0x12
        SERVER_KEEP_ALIVE                 0x13
        AUTHENTICATION_METHOD             0x15
        AUTHENTICATION_DATA               0x16
        REQUEST_PROBLEM_INFORMATION       0x17
        WILL_DELAY_INTERVAL               0x18
        REQUEST_RESPONSE_INFORMATION      0x19
        RESPONSE_INFORMATION              0x1A
        SERVER_REFERENCE                  0x1C
        REASON_STRING                     0x1F
        RECEIVE_MAXIMUM                   0x21
        TOPIC_ALIAS_MAXIMUM               0x22
        TOPIC_ALIAS                       0x23
        MAXIMUM_QOS                       0x24
        RETAIN_AVAILABLE                  0x25
        USER_PROPERTY                     0x26
        MAXIMUM_PACKET_SIZE               0x27
        WILDCARD_SUBSCRIPTION_AVAILABLE   0x28
        SUBSCRIPTION_IDENTIFIER_AVAILABLE 0x29
        SHARED_SUBSCRIPTION_AVAILABLE     0x2A
    }

    # Connect Return Codes (MQTT 3.1.1)
    variable CONNACK_CODES_311
    array set CONNACK_CODES_311 {
        0 "Connection Accepted"
        1 "Unacceptable Protocol Version"
        2 "Identifier Rejected"
        3 "Server Unavailable"
        4 "Bad Username or Password"
        5 "Not Authorized"
    }

    # Reason Codes (MQTT 5.0)
    variable REASON_CODES
    array set REASON_CODES {
        0x00 "Success"
        0x01 "Granted QoS 1"
        0x02 "Granted QoS 2"
        0x04 "Disconnect with Will Message"
        0x10 "No matching subscribers"
        0x11 "No subscription existed"
        0x18 "Continue authentication"
        0x19 "Re-authenticate"
        0x80 "Unspecified error"
        0x81 "Malformed Packet"
        0x82 "Protocol Error"
        0x83 "Implementation specific error"
        0x84 "Unsupported Protocol Version"
        0x85 "Client Identifier not valid"
        0x86 "Bad User Name or Password"
        0x87 "Not authorized"
        0x88 "Server unavailable"
        0x89 "Server busy"
        0x8A "Banned"
        0x8B "Server shutting down"
        0x8C "Bad authentication method"
        0x8D "Keep Alive timeout"
        0x8E "Session taken over"
        0x8F "Topic Filter invalid"
        0x90 "Topic Name invalid"
        0x91 "Packet Identifier in use"
        0x92 "Packet Identifier not found"
        0x93 "Receive Maximum exceeded"
        0x94 "Topic Alias invalid"
        0x95 "Packet too large"
        0x96 "Message rate too high"
        0x97 "Quota exceeded"
        0x98 "Administrative action"
        0x99 "Payload format invalid"
        0x9A "Retain not supported"
        0x9B "QoS not supported"
        0x9C "Use another server"
        0x9D "Server moved"
        0x9E "Shared Subscriptions not supported"
        0x9F "Connection rate exceeded"
        0xA0 "Maximum connect time"
        0xA1 "Subscription Identifiers not supported"
        0xA2 "Wildcard Subscriptions not supported"
    }

    # Encode Variable Byte Integer
    proc encode_varint {value} {
        set result ""
        while {1} {
            set byte [expr {$value % 128}]
            set value [expr {$value / 128}]
            if {$value > 0} {
                set byte [expr {$byte | 0x80}]
            }
            append result [binary format c $byte]
            if {$value == 0} {
                break
            }
        }
        return $result
    }

    # Decode Variable Byte Integer
    proc decode_varint {data offset_var} {
        upvar $offset_var offset
        set multiplier 1
        set value 0
        while {1} {
            binary scan $data "@${offset}c" byte
            set byte [expr {$byte & 0xFF}]
            incr offset
            set value [expr {$value + (($byte & 0x7F) * $multiplier)}]
            set multiplier [expr {$multiplier * 128}]
            if {($byte & 0x80) == 0} {
                break
            }
            if {$multiplier > 2097152} {
                error "Malformed Variable Byte Integer"
            }
        }
        return $value
    }

    # Encode UTF-8 String with length prefix
    proc encode_string {str} {
        set len [string length $str]
        return [binary format S $len]$str
    }

    # Decode UTF-8 String with length prefix
    proc decode_string {data offset_var} {
        upvar $offset_var offset
        binary scan $data "@${offset}S" len
        set len [expr {$len & 0xFFFF}]
        incr offset 2
        set str [string range $data $offset [expr {$offset + $len - 1}]]
        incr offset $len
        return $str
    }

    # Encode Binary Data with length prefix
    proc encode_binary {data} {
        set len [string length $data]
        return [binary format S $len]$data
    }

    # Decode Binary Data with length prefix
    proc decode_binary {data offset_var} {
        upvar $offset_var offset
        binary scan $data "@${offset}S" len
        set len [expr {$len & 0xFFFF}]
        incr offset 2
        set bin [string range $data $offset [expr {$offset + $len - 1}]]
        incr offset $len
        return $bin
    }

    # Encode MQTT 5.0 Properties
    proc encode_properties {props} {
        variable PROPERTIES
        set result ""

        foreach {name value} $props {
            switch -exact $name {
                session_expiry_interval {
                    append result [binary format c $PROPERTIES(SESSION_EXPIRY_INTERVAL)]
                    append result [binary format I $value]
                }
                receive_maximum {
                    append result [binary format c $PROPERTIES(RECEIVE_MAXIMUM)]
                    append result [binary format S $value]
                }
                maximum_packet_size {
                    append result [binary format c $PROPERTIES(MAXIMUM_PACKET_SIZE)]
                    append result [binary format I $value]
                }
                topic_alias_maximum {
                    append result [binary format c $PROPERTIES(TOPIC_ALIAS_MAXIMUM)]
                    append result [binary format S $value]
                }
                request_response_information {
                    append result [binary format c $PROPERTIES(REQUEST_RESPONSE_INFORMATION)]
                    append result [binary format c $value]
                }
                request_problem_information {
                    append result [binary format c $PROPERTIES(REQUEST_PROBLEM_INFORMATION)]
                    append result [binary format c $value]
                }
                user_property {
                    foreach {key val} $value {
                        append result [binary format c $PROPERTIES(USER_PROPERTY)]
                        append result [encode_string $key]
                        append result [encode_string $val]
                    }
                }
                authentication_method {
                    append result [binary format c $PROPERTIES(AUTHENTICATION_METHOD)]
                    append result [encode_string $value]
                }
                authentication_data {
                    append result [binary format c $PROPERTIES(AUTHENTICATION_DATA)]
                    append result [encode_binary $value]
                }
                will_delay_interval {
                    append result [binary format c $PROPERTIES(WILL_DELAY_INTERVAL)]
                    append result [binary format I $value]
                }
                payload_format_indicator {
                    append result [binary format c $PROPERTIES(PAYLOAD_FORMAT_INDICATOR)]
                    append result [binary format c $value]
                }
                message_expiry_interval {
                    append result [binary format c $PROPERTIES(MESSAGE_EXPIRY_INTERVAL)]
                    append result [binary format I $value]
                }
                content_type {
                    append result [binary format c $PROPERTIES(CONTENT_TYPE)]
                    append result [encode_string $value]
                }
                response_topic {
                    append result [binary format c $PROPERTIES(RESPONSE_TOPIC)]
                    append result [encode_string $value]
                }
                correlation_data {
                    append result [binary format c $PROPERTIES(CORRELATION_DATA)]
                    append result [encode_binary $value]
                }
                subscription_identifier {
                    append result [binary format c $PROPERTIES(SUBSCRIPTION_IDENTIFIER)]
                    append result [encode_varint $value]
                }
                topic_alias {
                    append result [binary format c $PROPERTIES(TOPIC_ALIAS)]
                    append result [binary format S $value]
                }
            }
        }

        return [encode_varint [string length $result]]$result
    }

    # Decode MQTT 5.0 Properties
    proc decode_properties {data offset_var} {
        variable PROPERTIES
        upvar $offset_var offset

        set props_len [decode_varint $data offset]
        set props_end [expr {$offset + $props_len}]
        set result [dict create]

        while {$offset < $props_end} {
            binary scan $data "@${offset}c" prop_id
            set prop_id [expr {$prop_id & 0xFF}]
            incr offset

            switch -exact $prop_id {
                0x01 { ;# PAYLOAD_FORMAT_INDICATOR
                    binary scan $data "@${offset}c" val
                    incr offset
                    dict set result payload_format_indicator $val
                }
                0x02 { ;# MESSAGE_EXPIRY_INTERVAL
                    binary scan $data "@${offset}I" val
                    incr offset 4
                    dict set result message_expiry_interval [expr {$val & 0xFFFFFFFF}]
                }
                0x03 { ;# CONTENT_TYPE
                    dict set result content_type [decode_string $data offset]
                }
                0x08 { ;# RESPONSE_TOPIC
                    dict set result response_topic [decode_string $data offset]
                }
                0x09 { ;# CORRELATION_DATA
                    dict set result correlation_data [decode_binary $data offset]
                }
                0x0B { ;# SUBSCRIPTION_IDENTIFIER
                    dict set result subscription_identifier [decode_varint $data offset]
                }
                0x11 { ;# SESSION_EXPIRY_INTERVAL
                    binary scan $data "@${offset}I" val
                    incr offset 4
                    dict set result session_expiry_interval [expr {$val & 0xFFFFFFFF}]
                }
                0x12 { ;# ASSIGNED_CLIENT_IDENTIFIER
                    dict set result assigned_client_identifier [decode_string $data offset]
                }
                0x13 { ;# SERVER_KEEP_ALIVE
                    binary scan $data "@${offset}S" val
                    incr offset 2
                    dict set result server_keep_alive [expr {$val & 0xFFFF}]
                }
                0x15 { ;# AUTHENTICATION_METHOD
                    dict set result authentication_method [decode_string $data offset]
                }
                0x16 { ;# AUTHENTICATION_DATA
                    dict set result authentication_data [decode_binary $data offset]
                }
                0x1A { ;# RESPONSE_INFORMATION
                    dict set result response_information [decode_string $data offset]
                }
                0x1C { ;# SERVER_REFERENCE
                    dict set result server_reference [decode_string $data offset]
                }
                0x1F { ;# REASON_STRING
                    dict set result reason_string [decode_string $data offset]
                }
                0x21 { ;# RECEIVE_MAXIMUM
                    binary scan $data "@${offset}S" val
                    incr offset 2
                    dict set result receive_maximum [expr {$val & 0xFFFF}]
                }
                0x22 { ;# TOPIC_ALIAS_MAXIMUM
                    binary scan $data "@${offset}S" val
                    incr offset 2
                    dict set result topic_alias_maximum [expr {$val & 0xFFFF}]
                }
                0x23 { ;# TOPIC_ALIAS
                    binary scan $data "@${offset}S" val
                    incr offset 2
                    dict set result topic_alias [expr {$val & 0xFFFF}]
                }
                0x24 { ;# MAXIMUM_QOS
                    binary scan $data "@${offset}c" val
                    incr offset
                    dict set result maximum_qos [expr {$val & 0xFF}]
                }
                0x25 { ;# RETAIN_AVAILABLE
                    binary scan $data "@${offset}c" val
                    incr offset
                    dict set result retain_available [expr {$val & 0xFF}]
                }
                0x26 { ;# USER_PROPERTY
                    set key [decode_string $data offset]
                    set val [decode_string $data offset]
                    dict lappend result user_property [list $key $val]
                }
                0x27 { ;# MAXIMUM_PACKET_SIZE
                    binary scan $data "@${offset}I" val
                    incr offset 4
                    dict set result maximum_packet_size [expr {$val & 0xFFFFFFFF}]
                }
                0x28 { ;# WILDCARD_SUBSCRIPTION_AVAILABLE
                    binary scan $data "@${offset}c" val
                    incr offset
                    dict set result wildcard_subscription_available [expr {$val & 0xFF}]
                }
                0x29 { ;# SUBSCRIPTION_IDENTIFIER_AVAILABLE
                    binary scan $data "@${offset}c" val
                    incr offset
                    dict set result subscription_identifier_available [expr {$val & 0xFF}]
                }
                0x2A { ;# SHARED_SUBSCRIPTION_AVAILABLE
                    binary scan $data "@${offset}c" val
                    incr offset
                    dict set result shared_subscription_available [expr {$val & 0xFF}]
                }
                default {
                    error "Unknown property identifier: $prop_id"
                }
            }
        }

        return $result
    }

    # Build CONNECT packet
    proc build_connect {args} {
        variable PACKET_TYPES

        # Default options
        array set opts {
            client_id       ""
            clean_session   1
            keep_alive      60
            username        ""
            password        ""
            will_topic      ""
            will_message    ""
            will_qos        0
            will_retain     0
            protocol_version 4
            properties      {}
        }
        array set opts $args

        # Variable header
        if {$opts(protocol_version) == 5} {
            set protocol_name "MQTT"
            set protocol_level 5
        } else {
            set protocol_name "MQTT"
            set protocol_level 4
        }

        set var_header [encode_string $protocol_name]
        append var_header [binary format c $protocol_level]

        # Connect flags
        set flags 0
        if {$opts(clean_session)} {
            set flags [expr {$flags | 0x02}]
        }
        if {$opts(will_topic) ne ""} {
            set flags [expr {$flags | 0x04}]
            set flags [expr {$flags | ($opts(will_qos) << 3)}]
            if {$opts(will_retain)} {
                set flags [expr {$flags | 0x20}]
            }
        }
        if {$opts(password) ne ""} {
            set flags [expr {$flags | 0x40}]
        }
        if {$opts(username) ne ""} {
            set flags [expr {$flags | 0x80}]
        }

        append var_header [binary format c $flags]
        append var_header [binary format S $opts(keep_alive)]

        # MQTT 5.0 Properties
        if {$opts(protocol_version) == 5} {
            append var_header [encode_properties $opts(properties)]
        }

        # Payload
        set payload [encode_string $opts(client_id)]

        if {$opts(will_topic) ne ""} {
            if {$opts(protocol_version) == 5 && [dict exists $opts(properties) will_properties]} {
                append payload [encode_properties [dict get $opts(properties) will_properties]]
            }
            append payload [encode_string $opts(will_topic)]
            append payload [encode_string $opts(will_message)]
        }

        if {$opts(username) ne ""} {
            append payload [encode_string $opts(username)]
        }
        if {$opts(password) ne ""} {
            append payload [encode_string $opts(password)]
        }

        # Fixed header
        set remaining_len [expr {[string length $var_header] + [string length $payload]}]
        set fixed_header [binary format c [expr {$PACKET_TYPES(CONNECT) << 4}]]
        append fixed_header [encode_varint $remaining_len]

        return "$fixed_header$var_header$payload"
    }

    # Parse CONNACK packet
    proc parse_connack {data protocol_version} {
        set offset 0

        # Skip fixed header
        binary scan $data "@0c" header_byte
        incr offset
        set remaining_len [decode_varint $data offset]

        # Variable header
        binary scan $data "@${offset}c" ack_flags
        incr offset
        binary scan $data "@${offset}c" reason_code
        set reason_code [expr {$reason_code & 0xFF}]
        incr offset

        set result [dict create]
        dict set result session_present [expr {$ack_flags & 0x01}]
        dict set result reason_code $reason_code

        if {$protocol_version == 5 && $offset < [string length $data]} {
            dict set result properties [decode_properties $data offset]
        }

        return $result
    }

    # Build PUBLISH packet
    proc build_publish {topic message args} {
        variable PACKET_TYPES

        array set opts {
            qos             0
            retain          0
            dup             0
            packet_id       0
            protocol_version 4
            properties      {}
        }
        array set opts $args

        # Fixed header flags
        set flags [expr {$PACKET_TYPES(PUBLISH) << 4}]
        if {$opts(retain)} {
            set flags [expr {$flags | 0x01}]
        }
        set flags [expr {$flags | ($opts(qos) << 1)}]
        if {$opts(dup)} {
            set flags [expr {$flags | 0x08}]
        }

        # Variable header
        set var_header [encode_string $topic]

        if {$opts(qos) > 0} {
            append var_header [binary format S $opts(packet_id)]
        }

        # MQTT 5.0 Properties
        if {$opts(protocol_version) == 5} {
            append var_header [encode_properties $opts(properties)]
        }

        # Payload
        set payload $message

        # Fixed header
        set remaining_len [expr {[string length $var_header] + [string length $payload]}]
        set fixed_header [binary format c $flags]
        append fixed_header [encode_varint $remaining_len]

        return "$fixed_header$var_header$payload"
    }

    # Parse PUBLISH packet
    proc parse_publish {data protocol_version} {
        set offset 0

        # Fixed header
        binary scan $data "@0c" header_byte
        set header_byte [expr {$header_byte & 0xFF}]
        set dup [expr {($header_byte & 0x08) >> 3}]
        set qos [expr {($header_byte & 0x06) >> 1}]
        set retain [expr {$header_byte & 0x01}]
        incr offset

        set remaining_len [decode_varint $data offset]
        set payload_start $offset

        # Variable header
        set topic [decode_string $data offset]

        set packet_id 0
        if {$qos > 0} {
            binary scan $data "@${offset}S" packet_id
            set packet_id [expr {$packet_id & 0xFFFF}]
            incr offset 2
        }

        set properties {}
        if {$protocol_version == 5} {
            set properties [decode_properties $data offset]
        }

        # Payload
        set payload_len [expr {$remaining_len - ($offset - $payload_start)}]
        set message [string range $data $offset [expr {$offset + $payload_len - 1}]]

        return [dict create \
            dup $dup \
            qos $qos \
            retain $retain \
            topic $topic \
            packet_id $packet_id \
            properties $properties \
            message $message]
    }

    # Build PUBACK/PUBREC/PUBREL/PUBCOMP packet
    proc build_pubresponse {type packet_id args} {
        variable PACKET_TYPES

        array set opts {
            reason_code     0
            protocol_version 4
            properties      {}
        }
        array set opts $args

        set packet_type $PACKET_TYPES($type)

        # Fixed header flags (PUBREL has 0x02)
        if {$type eq "PUBREL"} {
            set flags [expr {($packet_type << 4) | 0x02}]
        } else {
            set flags [expr {$packet_type << 4}]
        }

        # Variable header
        set var_header [binary format S $packet_id]

        if {$opts(protocol_version) == 5} {
            append var_header [binary format c $opts(reason_code)]
            if {[dict size $opts(properties)] > 0} {
                append var_header [encode_properties $opts(properties)]
            }
        }

        # Fixed header
        set remaining_len [string length $var_header]
        set fixed_header [binary format c $flags]
        append fixed_header [encode_varint $remaining_len]

        return "$fixed_header$var_header"
    }

    # Parse PUBACK/PUBREC/PUBREL/PUBCOMP packet
    proc parse_pubresponse {data protocol_version} {
        set offset 0

        # Fixed header
        binary scan $data "@0c" header_byte
        incr offset
        set remaining_len [decode_varint $data offset]

        # Variable header
        binary scan $data "@${offset}S" packet_id
        set packet_id [expr {$packet_id & 0xFFFF}]
        incr offset 2

        set result [dict create packet_id $packet_id]

        if {$protocol_version == 5 && $remaining_len > 2} {
            binary scan $data "@${offset}c" reason_code
            set reason_code [expr {$reason_code & 0xFF}]
            incr offset
            dict set result reason_code $reason_code

            if {$remaining_len > 3} {
                dict set result properties [decode_properties $data offset]
            }
        }

        return $result
    }

    # Build SUBSCRIBE packet
    proc build_subscribe {packet_id subscriptions args} {
        variable PACKET_TYPES

        array set opts {
            protocol_version 4
            properties      {}
        }
        array set opts $args

        # Fixed header (flags = 0x02 for SUBSCRIBE)
        set flags [expr {($PACKET_TYPES(SUBSCRIBE) << 4) | 0x02}]

        # Variable header
        set var_header [binary format S $packet_id]

        if {$opts(protocol_version) == 5} {
            append var_header [encode_properties $opts(properties)]
        }

        # Payload
        set payload ""
        foreach {topic qos} $subscriptions {
            append payload [encode_string $topic]
            if {$opts(protocol_version) == 5} {
                # Subscription options (QoS + No Local + Retain As Published + Retain Handling)
                set sub_opts [expr {$qos & 0x03}]
                append payload [binary format c $sub_opts]
            } else {
                append payload [binary format c $qos]
            }
        }

        # Fixed header
        set remaining_len [expr {[string length $var_header] + [string length $payload]}]
        set fixed_header [binary format c $flags]
        append fixed_header [encode_varint $remaining_len]

        return "$fixed_header$var_header$payload"
    }

    # Parse SUBACK packet
    proc parse_suback {data protocol_version} {
        set offset 0

        # Fixed header
        binary scan $data "@0c" header_byte
        incr offset
        set remaining_len [decode_varint $data offset]
        set payload_start $offset

        # Variable header
        binary scan $data "@${offset}S" packet_id
        set packet_id [expr {$packet_id & 0xFFFF}]
        incr offset 2

        set properties {}
        if {$protocol_version == 5} {
            set properties [decode_properties $data offset]
        }

        # Payload - reason codes
        set reason_codes {}
        while {$offset < [expr {$payload_start + $remaining_len}]} {
            binary scan $data "@${offset}c" code
            lappend reason_codes [expr {$code & 0xFF}]
            incr offset
        }

        return [dict create \
            packet_id $packet_id \
            properties $properties \
            reason_codes $reason_codes]
    }

    # Build UNSUBSCRIBE packet
    proc build_unsubscribe {packet_id topics args} {
        variable PACKET_TYPES

        array set opts {
            protocol_version 4
            properties      {}
        }
        array set opts $args

        # Fixed header (flags = 0x02 for UNSUBSCRIBE)
        set flags [expr {($PACKET_TYPES(UNSUBSCRIBE) << 4) | 0x02}]

        # Variable header
        set var_header [binary format S $packet_id]

        if {$opts(protocol_version) == 5} {
            append var_header [encode_properties $opts(properties)]
        }

        # Payload
        set payload ""
        foreach topic $topics {
            append payload [encode_string $topic]
        }

        # Fixed header
        set remaining_len [expr {[string length $var_header] + [string length $payload]}]
        set fixed_header [binary format c $flags]
        append fixed_header [encode_varint $remaining_len]

        return "$fixed_header$var_header$payload"
    }

    # Parse UNSUBACK packet
    proc parse_unsuback {data protocol_version} {
        set offset 0

        # Fixed header
        binary scan $data "@0c" header_byte
        incr offset
        set remaining_len [decode_varint $data offset]
        set payload_start $offset

        # Variable header
        binary scan $data "@${offset}S" packet_id
        set packet_id [expr {$packet_id & 0xFFFF}]
        incr offset 2

        set result [dict create packet_id $packet_id]

        if {$protocol_version == 5} {
            dict set result properties [decode_properties $data offset]

            # Payload - reason codes
            set reason_codes {}
            while {$offset < [expr {$payload_start + $remaining_len}]} {
                binary scan $data "@${offset}c" code
                lappend reason_codes [expr {$code & 0xFF}]
                incr offset
            }
            dict set result reason_codes $reason_codes
        }

        return $result
    }

    # Build PINGREQ packet
    proc build_pingreq {} {
        variable PACKET_TYPES
        return [binary format cc [expr {$PACKET_TYPES(PINGREQ) << 4}] 0]
    }

    # Build DISCONNECT packet
    proc build_disconnect {args} {
        variable PACKET_TYPES

        array set opts {
            reason_code     0
            protocol_version 4
            properties      {}
        }
        array set opts $args

        set flags [expr {$PACKET_TYPES(DISCONNECT) << 4}]

        if {$opts(protocol_version) == 5} {
            set var_header [binary format c $opts(reason_code)]
            if {[dict size $opts(properties)] > 0} {
                append var_header [encode_properties $opts(properties)]
            }
            set remaining_len [string length $var_header]
            set fixed_header [binary format c $flags]
            append fixed_header [encode_varint $remaining_len]
            return "$fixed_header$var_header"
        } else {
            return [binary format cc $flags 0]
        }
    }

    # Get packet type from data
    proc get_packet_type {data} {
        binary scan $data c header_byte
        return [expr {($header_byte & 0xF0) >> 4}]
    }

    # Get packet length
    proc get_packet_length {data} {
        set offset 1
        set remaining_len [decode_varint $data offset]
        return [expr {$offset + $remaining_len}]
    }
}
