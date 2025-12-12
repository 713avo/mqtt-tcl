#!/usr/bin/env tclsh
# test_api.tcl - Unit tests for MQTT client API

set script_dir [file dirname [file normalize [info script]]]
set project_dir [file dirname $script_dir]

source [file join $script_dir test_framework.tcl]

# Add package path
lappend auto_path $project_dir
package require mqtt

# =============================================================================
# Client Creation Tests
# =============================================================================

test "new: creates client" {
    set client [mqtt::new]
    assert_match "mqtt_client_*" $client
    mqtt::destroy $client
}

test "new: multiple clients have unique ids" {
    set client1 [mqtt::new]
    set client2 [mqtt::new]
    set client3 [mqtt::new]

    assert_not_equal $client1 $client2
    assert_not_equal $client2 $client3
    assert_not_equal $client1 $client3

    mqtt::destroy $client1
    mqtt::destroy $client2
    mqtt::destroy $client3
}

test "new: with initial options" {
    set client [mqtt::new \
        -host "test.example.com" \
        -port 8883 \
        -ssl 1]

    assert_equal "test.example.com" [mqtt::cget $client -host]
    assert_equal 8883 [mqtt::cget $client -port]
    assert_equal 1 [mqtt::cget $client -ssl]

    mqtt::destroy $client
}

# =============================================================================
# Configuration Tests
# =============================================================================

test "configure: host" {
    set client [mqtt::new]
    mqtt::configure $client -host "broker.example.com"
    assert_equal "broker.example.com" [mqtt::cget $client host]
    mqtt::destroy $client
}

test "configure: port" {
    set client [mqtt::new]
    mqtt::configure $client -port 8883
    assert_equal 8883 [mqtt::cget $client port]
    mqtt::destroy $client
}

test "configure: client_id" {
    set client [mqtt::new]
    mqtt::configure $client -client_id "my_custom_client"
    assert_equal "my_custom_client" [mqtt::cget $client client_id]
    mqtt::destroy $client
}

test "configure: protocol_version 4" {
    set client [mqtt::new]
    mqtt::configure $client -protocol_version 4
    assert_equal 4 [mqtt::cget $client protocol_version]
    mqtt::destroy $client
}

test "configure: protocol_version 5" {
    set client [mqtt::new]
    mqtt::configure $client -protocol_version 5
    assert_equal 5 [mqtt::cget $client protocol_version]
    mqtt::destroy $client
}

test "configure: clean_session" {
    set client [mqtt::new]
    mqtt::configure $client -clean_session 0
    assert_equal 0 [mqtt::cget $client clean_session]
    mqtt::configure $client -clean_session 1
    assert_equal 1 [mqtt::cget $client clean_session]
    mqtt::destroy $client
}

test "configure: keep_alive" {
    set client [mqtt::new]
    mqtt::configure $client -keep_alive 120
    assert_equal 120 [mqtt::cget $client keep_alive]
    mqtt::destroy $client
}

test "configure: username and password" {
    set client [mqtt::new]
    mqtt::configure $client -username "testuser" -password "testpass"
    assert_equal "testuser" [mqtt::cget $client username]
    assert_equal "testpass" [mqtt::cget $client password]
    mqtt::destroy $client
}

test "configure: ssl options" {
    set client [mqtt::new]
    mqtt::configure $client \
        -ssl 1 \
        -ssl_cafile "/path/to/ca.crt" \
        -ssl_certfile "/path/to/client.crt" \
        -ssl_keyfile "/path/to/client.key" \
        -ssl_require 1

    assert_equal 1 [mqtt::cget $client ssl]
    assert_equal "/path/to/ca.crt" [mqtt::cget $client ssl_cafile]
    assert_equal "/path/to/client.crt" [mqtt::cget $client ssl_certfile]
    assert_equal "/path/to/client.key" [mqtt::cget $client ssl_keyfile]
    assert_equal 1 [mqtt::cget $client ssl_require]

    mqtt::destroy $client
}

test "configure: will options" {
    set client [mqtt::new]
    mqtt::configure $client \
        -will_topic "status/client" \
        -will_message "offline" \
        -will_qos 1 \
        -will_retain 1

    assert_equal "status/client" [mqtt::cget $client will_topic]
    assert_equal "offline" [mqtt::cget $client will_message]
    assert_equal 1 [mqtt::cget $client will_qos]
    assert_equal 1 [mqtt::cget $client will_retain]

    mqtt::destroy $client
}

test "configure: auto_reconnect" {
    set client [mqtt::new]
    mqtt::configure $client -auto_reconnect 1 -reconnect_delay 10000
    assert_equal 1 [mqtt::cget $client auto_reconnect]
    assert_equal 10000 [mqtt::cget $client reconnect_delay]
    mqtt::destroy $client
}

test "configure: callbacks" {
    set client [mqtt::new]
    mqtt::configure $client \
        -on_connect {puts "connected"} \
        -on_disconnect {puts "disconnected"} \
        -on_message {puts "message"} \
        -on_error {puts "error"}

    assert_equal {puts "connected"} [mqtt::cget $client on_connect]
    assert_equal {puts "disconnected"} [mqtt::cget $client on_disconnect]
    assert_equal {puts "message"} [mqtt::cget $client on_message]
    assert_equal {puts "error"} [mqtt::cget $client on_error]

    mqtt::destroy $client
}

test "configure: invalid option" {
    set client [mqtt::new]
    assert_error {
        mqtt::configure $client -invalid_option "value"
    } "*Unknown option*"
    mqtt::destroy $client
}

test "configure: multiple options at once" {
    set client [mqtt::new]
    mqtt::configure $client \
        -host "broker.test.com" \
        -port 1883 \
        -client_id "test_client" \
        -username "user" \
        -password "pass" \
        -keep_alive 30

    assert_equal "broker.test.com" [mqtt::cget $client host]
    assert_equal 1883 [mqtt::cget $client port]
    assert_equal "test_client" [mqtt::cget $client client_id]
    assert_equal "user" [mqtt::cget $client username]
    assert_equal "pass" [mqtt::cget $client password]
    assert_equal 30 [mqtt::cget $client keep_alive]

    mqtt::destroy $client
}

# =============================================================================
# cget Tests
# =============================================================================

test "cget: with and without dash" {
    set client [mqtt::new]
    mqtt::configure $client -host "test.com"

    # Both should work
    assert_equal "test.com" [mqtt::cget $client -host]
    assert_equal "test.com" [mqtt::cget $client host]

    mqtt::destroy $client
}

test "cget: unknown client" {
    assert_error {
        mqtt::cget "invalid_client_id" host
    } "*Unknown MQTT client*"
}

# =============================================================================
# Default Values Tests
# =============================================================================

test "defaults: host" {
    set client [mqtt::new]
    assert_equal "localhost" [mqtt::cget $client host]
    mqtt::destroy $client
}

test "defaults: port" {
    set client [mqtt::new]
    assert_equal 1883 [mqtt::cget $client port]
    mqtt::destroy $client
}

test "defaults: ssl" {
    set client [mqtt::new]
    assert_equal 0 [mqtt::cget $client ssl]
    mqtt::destroy $client
}

test "defaults: protocol_version" {
    set client [mqtt::new]
    assert_equal 4 [mqtt::cget $client protocol_version]
    mqtt::destroy $client
}

test "defaults: clean_session" {
    set client [mqtt::new]
    assert_equal 1 [mqtt::cget $client clean_session]
    mqtt::destroy $client
}

test "defaults: keep_alive" {
    set client [mqtt::new]
    assert_equal 60 [mqtt::cget $client keep_alive]
    mqtt::destroy $client
}

test "defaults: auto_reconnect" {
    set client [mqtt::new]
    assert_equal 0 [mqtt::cget $client auto_reconnect]
    mqtt::destroy $client
}

# =============================================================================
# is_connected Tests
# =============================================================================

test "is_connected: initially false" {
    set client [mqtt::new]
    assert_false [mqtt::is_connected $client]
    mqtt::destroy $client
}

test "is_connected: unknown client" {
    assert_false [mqtt::is_connected "nonexistent_client"]
}

# =============================================================================
# destroy Tests
# =============================================================================

test "destroy: removes client" {
    set client [mqtt::new]
    mqtt::destroy $client

    # Should return false for destroyed client
    assert_false [mqtt::is_connected $client]
}

test "destroy: multiple times safe" {
    set client [mqtt::new]
    mqtt::destroy $client
    mqtt::destroy $client  ;# Should not error
}

test "destroy: unknown client safe" {
    # Should not error
    mqtt::destroy "nonexistent_client"
}

# =============================================================================
# Topic Matching Tests
# =============================================================================

test "topic_matches: exact match" {
    assert_true [mqtt::topic_matches "sensors/temp" "sensors/temp"]
}

test "topic_matches: no match" {
    assert_false [mqtt::topic_matches "sensors/temp" "sensors/humidity"]
}

test "topic_matches: single level wildcard" {
    assert_true [mqtt::topic_matches "sensors/+/temp" "sensors/room1/temp"]
    assert_true [mqtt::topic_matches "sensors/+/temp" "sensors/room2/temp"]
    assert_false [mqtt::topic_matches "sensors/+/temp" "sensors/temp"]
    assert_false [mqtt::topic_matches "sensors/+/temp" "sensors/room1/sub/temp"]
}

test "topic_matches: multi level wildcard" {
    assert_true [mqtt::topic_matches "sensors/#" "sensors/temp"]
    assert_true [mqtt::topic_matches "sensors/#" "sensors/room/temp"]
    assert_true [mqtt::topic_matches "sensors/#" "sensors/room/sub/temp"]
    assert_true [mqtt::topic_matches "#" "anything/here"]
}

test "topic_matches: combined wildcards" {
    assert_true [mqtt::topic_matches "sensors/+/+/temp" "sensors/bldg1/room1/temp"]
    assert_true [mqtt::topic_matches "+/+/#" "a/b/c/d/e"]
}

test "topic_matches: edge cases" {
    assert_true [mqtt::topic_matches "a/b/c" "a/b/c"]
    assert_false [mqtt::topic_matches "a/b/c" "a/b"]
    assert_false [mqtt::topic_matches "a/b" "a/b/c"]
    assert_true [mqtt::topic_matches "a/+/c" "a/b/c"]
    assert_false [mqtt::topic_matches "a/+/c" "a/b/c/d"]
}

# =============================================================================
# Error Cases Tests
# =============================================================================

test "configure: unknown client" {
    assert_error {
        mqtt::configure "invalid_client" -host "test"
    } "*Unknown MQTT client*"
}

test "publish: not connected" {
    set client [mqtt::new]
    assert_error {
        mqtt::publish $client "topic" "message"
    } "*Not connected*"
    mqtt::destroy $client
}

test "subscribe: not connected" {
    set client [mqtt::new]
    assert_error {
        mqtt::subscribe $client "topic" callback
    } "*Not connected*"
    mqtt::destroy $client
}

test "unsubscribe: not connected" {
    set client [mqtt::new]
    assert_error {
        mqtt::unsubscribe $client "topic"
    } "*Not connected*"
    mqtt::destroy $client
}

# =============================================================================
# Run Tests
# =============================================================================

puts ""
puts "MQTT API Tests"
puts ""

set result [run_tests]

exit [expr {$result ? 0 : 1}]
