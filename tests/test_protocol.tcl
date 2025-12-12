#!/usr/bin/env tclsh
# test_protocol.tcl - Unit tests for MQTT protocol encoding/decoding

set script_dir [file dirname [file normalize [info script]]]
set project_dir [file dirname $script_dir]

source [file join $script_dir test_framework.tcl]
source [file join $project_dir mqtt mqtt_protocol.tcl]

# =============================================================================
# Variable Byte Integer Tests
# =============================================================================

test "varint: encode 0" {
    set result [::mqtt::protocol::encode_varint 0]
    assert_equal "\x00" $result
}

test "varint: encode 127" {
    set result [::mqtt::protocol::encode_varint 127]
    assert_equal "\x7f" $result
}

test "varint: encode 128" {
    set result [::mqtt::protocol::encode_varint 128]
    # 128 = 0x80 0x01
    assert_equal "\x80\x01" $result
}

test "varint: encode 16383" {
    set result [::mqtt::protocol::encode_varint 16383]
    # 16383 = 0xff 0x7f
    assert_equal "\xff\x7f" $result
}

test "varint: encode 16384" {
    set result [::mqtt::protocol::encode_varint 16384]
    # 16384 = 0x80 0x80 0x01
    assert_equal "\x80\x80\x01" $result
}

test "varint: decode 0" {
    set offset 0
    set result [::mqtt::protocol::decode_varint "\x00" offset]
    assert_equal 0 $result
    assert_equal 1 $offset
}

test "varint: decode 127" {
    set offset 0
    set result [::mqtt::protocol::decode_varint "\x7f" offset]
    assert_equal 127 $result
}

test "varint: decode 128" {
    set offset 0
    set result [::mqtt::protocol::decode_varint "\x80\x01" offset]
    assert_equal 128 $result
    assert_equal 2 $offset
}

test "varint: decode 16383" {
    set offset 0
    set result [::mqtt::protocol::decode_varint "\xff\x7f" offset]
    assert_equal 16383 $result
}

test "varint: roundtrip large values" {
    foreach val {0 1 127 128 255 256 16383 16384 65535 2097151} {
        set encoded [::mqtt::protocol::encode_varint $val]
        set offset 0
        set decoded [::mqtt::protocol::decode_varint $encoded offset]
        assert_equal $val $decoded "Roundtrip failed for $val"
    }
}

# =============================================================================
# String Encoding Tests
# =============================================================================

test "string: encode empty" {
    set result [::mqtt::protocol::encode_string ""]
    assert_equal "\x00\x00" $result
}

test "string: encode hello" {
    set result [::mqtt::protocol::encode_string "hello"]
    # Length prefix (2 bytes big-endian) + string
    assert_equal "\x00\x05hello" $result
}

test "string: decode hello" {
    set offset 0
    set result [::mqtt::protocol::decode_string "\x00\x05hello" offset]
    assert_equal "hello" $result
    assert_equal 7 $offset
}

test "string: roundtrip" {
    foreach str {"" "a" "hello" "hello world" "test/topic/path"} {
        set encoded [::mqtt::protocol::encode_string $str]
        set offset 0
        set decoded [::mqtt::protocol::decode_string $encoded offset]
        assert_equal $str $decoded
    }
}

# =============================================================================
# Binary Encoding Tests
# =============================================================================

test "binary: encode" {
    set data [binary format c* {1 2 3 4 5}]
    set result [::mqtt::protocol::encode_binary $data]
    set expected "\x00\x05\x01\x02\x03\x04\x05"
    assert_equal $expected $result
}

test "binary: decode" {
    set offset 0
    set result [::mqtt::protocol::decode_binary "\x00\x05\x01\x02\x03\x04\x05" offset]
    binary scan $result c* bytes
    assert_equal {1 2 3 4 5} $bytes
}

# =============================================================================
# CONNECT Packet Tests
# =============================================================================

test "connect: basic packet structure" {
    set packet [::mqtt::protocol::build_connect \
        client_id "test_client" \
        clean_session 1 \
        keep_alive 60]

    # First byte should be CONNECT type (0x10)
    binary scan $packet c first_byte
    set packet_type [expr {($first_byte & 0xF0) >> 4}]
    assert_equal 1 $packet_type "Expected CONNECT packet type"
}

test "connect: contains protocol name MQTT" {
    set packet [::mqtt::protocol::build_connect client_id "test"]
    # Should contain "MQTT" protocol name
    assert {[string first "MQTT" $packet] >= 0}
}

test "connect: protocol version 4 (MQTT 3.1.1)" {
    set packet [::mqtt::protocol::build_connect \
        client_id "test" \
        protocol_version 4]

    # Find protocol version byte (after "MQTT")
    set mqtt_pos [string first "MQTT" $packet]
    binary scan $packet "@[expr {$mqtt_pos + 4}]c" version
    assert_equal 4 $version
}

test "connect: protocol version 5 (MQTT 5.0)" {
    set packet [::mqtt::protocol::build_connect \
        client_id "test" \
        protocol_version 5]

    set mqtt_pos [string first "MQTT" $packet]
    binary scan $packet "@[expr {$mqtt_pos + 4}]c" version
    assert_equal 5 $version
}

test "connect: with username flag" {
    set packet [::mqtt::protocol::build_connect \
        client_id "test" \
        username "user"]

    # Check username flag is set (0x80)
    set mqtt_pos [string first "MQTT" $packet]
    binary scan $packet "@[expr {$mqtt_pos + 5}]c" flags
    set flags [expr {$flags & 0xFF}]
    assert {($flags & 0x80) != 0} "Username flag should be set"
}

test "connect: with password flag" {
    set packet [::mqtt::protocol::build_connect \
        client_id "test" \
        username "user" \
        password "pass"]

    set mqtt_pos [string first "MQTT" $packet]
    binary scan $packet "@[expr {$mqtt_pos + 5}]c" flags
    set flags [expr {$flags & 0xFF}]
    assert {($flags & 0x40) != 0} "Password flag should be set"
}

test "connect: clean session flag" {
    set packet [::mqtt::protocol::build_connect \
        client_id "test" \
        clean_session 1]

    set mqtt_pos [string first "MQTT" $packet]
    binary scan $packet "@[expr {$mqtt_pos + 5}]c" flags
    set flags [expr {$flags & 0xFF}]
    assert {($flags & 0x02) != 0} "Clean session flag should be set"
}

test "connect: will flag" {
    set packet [::mqtt::protocol::build_connect \
        client_id "test" \
        will_topic "status" \
        will_message "offline"]

    set mqtt_pos [string first "MQTT" $packet]
    binary scan $packet "@[expr {$mqtt_pos + 5}]c" flags
    set flags [expr {$flags & 0xFF}]
    assert {($flags & 0x04) != 0} "Will flag should be set"
}

# =============================================================================
# PUBLISH Packet Tests
# =============================================================================

test "publish: QoS 0 packet" {
    set packet [::mqtt::protocol::build_publish "test/topic" "hello" \
        qos 0 retain 0]

    binary scan $packet c first_byte
    set first_byte [expr {$first_byte & 0xFF}]
    set packet_type [expr {($first_byte & 0xF0) >> 4}]
    set qos [expr {($first_byte & 0x06) >> 1}]

    assert_equal 3 $packet_type "Expected PUBLISH packet type"
    assert_equal 0 $qos "Expected QoS 0"
}

test "publish: QoS 1 packet" {
    set packet [::mqtt::protocol::build_publish "test/topic" "hello" \
        qos 1 packet_id 1234]

    binary scan $packet c first_byte
    set first_byte [expr {$first_byte & 0xFF}]
    set qos [expr {($first_byte & 0x06) >> 1}]
    assert_equal 1 $qos "Expected QoS 1"
}

test "publish: QoS 2 packet" {
    set packet [::mqtt::protocol::build_publish "test/topic" "hello" \
        qos 2 packet_id 1234]

    binary scan $packet c first_byte
    set first_byte [expr {$first_byte & 0xFF}]
    set qos [expr {($first_byte & 0x06) >> 1}]
    assert_equal 2 $qos "Expected QoS 2"
}

test "publish: retain flag" {
    set packet [::mqtt::protocol::build_publish "test/topic" "hello" \
        qos 0 retain 1]

    binary scan $packet c first_byte
    set first_byte [expr {$first_byte & 0xFF}]
    set retain [expr {$first_byte & 0x01}]
    assert_equal 1 $retain "Retain flag should be set"
}

test "publish: contains topic" {
    set packet [::mqtt::protocol::build_publish "my/test/topic" "message"]
    assert {[string first "my/test/topic" $packet] >= 0}
}

test "publish: contains message" {
    set packet [::mqtt::protocol::build_publish "topic" "test message payload"]
    assert {[string first "test message payload" $packet] >= 0}
}

test "publish: parse roundtrip" {
    set topic "sensors/temperature"
    set message "25.5"
    set packet [::mqtt::protocol::build_publish $topic $message \
        qos 1 retain 1 packet_id 42]

    set parsed [::mqtt::protocol::parse_publish $packet 4]
    assert_equal $topic [dict get $parsed topic]
    assert_equal $message [dict get $parsed message]
    assert_equal 1 [dict get $parsed qos]
    assert_equal 1 [dict get $parsed retain]
    assert_equal 42 [dict get $parsed packet_id]
}

# =============================================================================
# SUBSCRIBE Packet Tests
# =============================================================================

test "subscribe: packet type" {
    set packet [::mqtt::protocol::build_subscribe 1 {"test/topic" 0}]

    binary scan $packet c first_byte
    set first_byte [expr {$first_byte & 0xFF}]
    set packet_type [expr {($first_byte & 0xF0) >> 4}]
    assert_equal 8 $packet_type "Expected SUBSCRIBE packet type"
}

test "subscribe: fixed header flags" {
    set packet [::mqtt::protocol::build_subscribe 1 {"test/topic" 0}]

    binary scan $packet c first_byte
    set first_byte [expr {$first_byte & 0xFF}]
    # SUBSCRIBE must have 0x02 in lower nibble (0x82 = 130)
    assert_equal 130 $first_byte "Expected SUBSCRIBE header 0x82 (130)"
}

test "subscribe: contains topic" {
    set packet [::mqtt::protocol::build_subscribe 1 {"my/subscription/topic" 1}]
    assert {[string first "my/subscription/topic" $packet] >= 0}
}

test "subscribe: multiple topics" {
    set packet [::mqtt::protocol::build_subscribe 1 {"topic1" 0 "topic2" 1 "topic3" 2}]
    assert {[string first "topic1" $packet] >= 0}
    assert {[string first "topic2" $packet] >= 0}
    assert {[string first "topic3" $packet] >= 0}
}

# =============================================================================
# UNSUBSCRIBE Packet Tests
# =============================================================================

test "unsubscribe: packet type" {
    set packet [::mqtt::protocol::build_unsubscribe 1 {"test/topic"}]

    binary scan $packet c first_byte
    set first_byte [expr {$first_byte & 0xFF}]
    set packet_type [expr {($first_byte & 0xF0) >> 4}]
    assert_equal 10 $packet_type "Expected UNSUBSCRIBE packet type"
}

test "unsubscribe: fixed header flags" {
    set packet [::mqtt::protocol::build_unsubscribe 1 {"test/topic"}]

    binary scan $packet c first_byte
    set first_byte [expr {$first_byte & 0xFF}]
    # 0xA2 = 162
    assert_equal 162 $first_byte "Expected UNSUBSCRIBE header 0xA2 (162)"
}

# =============================================================================
# PINGREQ Packet Tests
# =============================================================================

test "pingreq: packet structure" {
    set packet [::mqtt::protocol::build_pingreq]

    # PINGREQ is just 2 bytes: 0xC0 0x00
    assert_equal 2 [string length $packet]

    binary scan $packet cc byte1 byte2
    set byte1 [expr {$byte1 & 0xFF}]
    set byte2 [expr {$byte2 & 0xFF}]
    # 0xC0 = 192, 0x00 = 0
    assert_equal 192 $byte1 "Expected PINGREQ header 0xC0 (192)"
    assert_equal 0 $byte2 "Expected remaining length 0"
}

# =============================================================================
# DISCONNECT Packet Tests
# =============================================================================

test "disconnect: MQTT 3.1.1 packet" {
    set packet [::mqtt::protocol::build_disconnect protocol_version 4]

    assert_equal 2 [string length $packet]

    binary scan $packet cc byte1 byte2
    set byte1 [expr {$byte1 & 0xFF}]
    set byte2 [expr {$byte2 & 0xFF}]
    # 0xE0 = 224
    assert_equal 224 $byte1 "Expected DISCONNECT header 0xE0 (224)"
    assert_equal 0 $byte2 "Expected remaining length 0"
}

test "disconnect: MQTT 5.0 with reason code" {
    set packet [::mqtt::protocol::build_disconnect \
        protocol_version 5 \
        reason_code 0x04]

    binary scan $packet c first_byte
    set first_byte [expr {$first_byte & 0xFF}]
    # 0xE0 = 224
    assert_equal 224 $first_byte "Expected DISCONNECT header 0xE0 (224)"

    # Should be longer than 2 bytes for MQTT 5.0 with reason
    assert_gt [string length $packet] 2
}

# =============================================================================
# Packet Type Detection Tests
# =============================================================================

test "get_packet_type: CONNECT" {
    set packet [::mqtt::protocol::build_connect client_id "test"]
    set type [::mqtt::protocol::get_packet_type $packet]
    assert_equal 1 $type
}

test "get_packet_type: PUBLISH" {
    set packet [::mqtt::protocol::build_publish "topic" "msg"]
    set type [::mqtt::protocol::get_packet_type $packet]
    assert_equal 3 $type
}

test "get_packet_type: SUBSCRIBE" {
    set packet [::mqtt::protocol::build_subscribe 1 {"topic" 0}]
    set type [::mqtt::protocol::get_packet_type $packet]
    assert_equal 8 $type
}

test "get_packet_type: PINGREQ" {
    set packet [::mqtt::protocol::build_pingreq]
    set type [::mqtt::protocol::get_packet_type $packet]
    assert_equal 12 $type
}

test "get_packet_type: DISCONNECT" {
    set packet [::mqtt::protocol::build_disconnect]
    set type [::mqtt::protocol::get_packet_type $packet]
    assert_equal 14 $type
}

# =============================================================================
# Packet Length Tests
# =============================================================================

test "get_packet_length: PINGREQ" {
    set packet [::mqtt::protocol::build_pingreq]
    set len [::mqtt::protocol::get_packet_length $packet]
    assert_equal 2 $len
}

test "get_packet_length: CONNECT" {
    set packet [::mqtt::protocol::build_connect client_id "test_client"]
    set len [::mqtt::protocol::get_packet_length $packet]
    assert_equal [string length $packet] $len
}

test "get_packet_length: PUBLISH" {
    set packet [::mqtt::protocol::build_publish "topic" "message payload"]
    set len [::mqtt::protocol::get_packet_length $packet]
    assert_equal [string length $packet] $len
}

# =============================================================================
# PUBACK/PUBREC/PUBREL/PUBCOMP Tests
# =============================================================================

test "puback: build and parse" {
    set packet [::mqtt::protocol::build_pubresponse PUBACK 12345]
    set parsed [::mqtt::protocol::parse_pubresponse $packet 4]
    assert_equal 12345 [dict get $parsed packet_id]
}

test "pubrec: build and parse" {
    set packet [::mqtt::protocol::build_pubresponse PUBREC 54321]
    set parsed [::mqtt::protocol::parse_pubresponse $packet 4]
    assert_equal 54321 [dict get $parsed packet_id]
}

test "pubrel: correct flags" {
    set packet [::mqtt::protocol::build_pubresponse PUBREL 100]
    binary scan $packet c first_byte
    set first_byte [expr {$first_byte & 0xFF}]
    # PUBREL has packet type 6 and flags 0x02 = 0x62 = 98
    assert_equal 98 $first_byte "Expected PUBREL header 0x62 (98)"
}

test "pubcomp: build and parse" {
    set packet [::mqtt::protocol::build_pubresponse PUBCOMP 9999]
    set parsed [::mqtt::protocol::parse_pubresponse $packet 4]
    assert_equal 9999 [dict get $parsed packet_id]
}

# =============================================================================
# Run Tests
# =============================================================================

puts ""
puts "MQTT Protocol Tests"
puts ""

set result [run_tests]

exit [expr {$result ? 0 : 1}]
