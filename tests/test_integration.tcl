#!/usr/bin/env tclsh
# test_integration.tcl - Integration tests with real MQTT broker
#
# These tests connect to test.mosquitto.org for real-world testing
# Requires network connectivity

set script_dir [file dirname [file normalize [info script]]]
set project_dir [file dirname $script_dir]

source [file join $script_dir test_framework.tcl]

# Add package path
lappend auto_path $project_dir
package require mqtt

# Test configuration
set TEST_BROKER "test.mosquitto.org"
set TEST_PORT 1883
set TEST_TIMEOUT 15000  ;# 15 seconds

# Unique prefix for this test run
set TEST_PREFIX "tcl_mqtt_test_[clock milliseconds]"

# Global state for callbacks
set ::test_connected 0
set ::test_disconnected 0
set ::test_error ""
set ::test_received_topic ""
set ::test_received_message ""
set ::test_messages {}
set ::test_delivered 0

# Reset test state
proc reset_test_state {} {
    set ::test_connected 0
    set ::test_disconnected 0
    set ::test_error ""
    set ::test_received_topic ""
    set ::test_received_message ""
    set ::test_messages {}
    set ::test_delivered 0
}

# Standard callbacks
proc test_on_connect {connack} {
    set ::test_connected 1
}

proc test_on_disconnect {reason} {
    set ::test_disconnected 1
}

proc test_on_error {error} {
    set ::test_error $error
    set ::test_connected -1
}

proc test_on_message {topic message qos retain properties} {
    set ::test_received_topic $topic
    set ::test_received_message $message
    lappend ::test_messages [list $topic $message $qos $retain]
}

proc test_on_delivered {response} {
    set ::test_delivered 1
}

# Helper to wait for condition with timeout
proc wait_for {condition {timeout 15000}} {
    set start [clock milliseconds]
    while {![uplevel 1 [list expr $condition]]} {
        set elapsed [expr {[clock milliseconds] - $start}]
        if {$elapsed > $timeout} {
            error "Timeout waiting for condition: $condition"
        }
        after 100
        update
    }
}

# =============================================================================
# Connection Tests
# =============================================================================

test "integration: connect to public broker" {
    global TEST_BROKER TEST_PORT TEST_PREFIX

    reset_test_state
    set client [mqtt::new]

    mqtt::configure $client \
        -host $TEST_BROKER \
        -port $TEST_PORT \
        -client_id "${TEST_PREFIX}_connect" \
        -on_connect test_on_connect \
        -on_error test_on_error

    mqtt::connect $client

    wait_for {$::test_connected == 1} 15000

    assert_equal 1 $::test_connected "Should connect successfully"
    assert_true [mqtt::is_connected $client]

    mqtt::disconnect $client
    mqtt::destroy $client
}

test "integration: disconnect cleanly" {
    global TEST_BROKER TEST_PORT TEST_PREFIX

    reset_test_state
    set client [mqtt::new]

    mqtt::configure $client \
        -host $TEST_BROKER \
        -port $TEST_PORT \
        -client_id "${TEST_PREFIX}_disconnect" \
        -on_connect test_on_connect \
        -on_disconnect test_on_disconnect \
        -on_error test_on_error

    mqtt::connect $client
    wait_for {$::test_connected == 1} 15000

    mqtt::disconnect $client

    # Give it a moment to process
    after 500
    update

    assert_false [mqtt::is_connected $client]

    mqtt::destroy $client
}

# =============================================================================
# Publish/Subscribe Tests
# =============================================================================

test "integration: publish QoS 0" {
    global TEST_BROKER TEST_PORT TEST_PREFIX

    reset_test_state
    set client [mqtt::new]

    mqtt::configure $client \
        -host $TEST_BROKER \
        -port $TEST_PORT \
        -client_id "${TEST_PREFIX}_pub_qos0" \
        -on_connect test_on_connect \
        -on_error test_on_error

    mqtt::connect $client
    wait_for {$::test_connected == 1} 15000

    # QoS 0 publish (fire and forget)
    set packet_id [mqtt::publish $client "${TEST_PREFIX}/test/qos0" "test message" -qos 0]
    assert_equal 0 $packet_id "QoS 0 should return packet_id 0"

    mqtt::disconnect $client
    mqtt::destroy $client
}

test "integration: publish QoS 1" {
    global TEST_BROKER TEST_PORT TEST_PREFIX

    reset_test_state
    set client [mqtt::new]

    mqtt::configure $client \
        -host $TEST_BROKER \
        -port $TEST_PORT \
        -client_id "${TEST_PREFIX}_pub_qos1" \
        -on_connect test_on_connect \
        -on_error test_on_error

    mqtt::connect $client
    wait_for {$::test_connected == 1} 15000

    # QoS 1 publish
    set packet_id [mqtt::publish $client "${TEST_PREFIX}/test/qos1" "test message" -qos 1]
    assert_gt $packet_id 0 "QoS 1 should return non-zero packet_id"

    # Wait for ack
    after 1000
    update

    mqtt::disconnect $client
    mqtt::destroy $client
}

test "integration: subscribe and receive message" {
    global TEST_BROKER TEST_PORT TEST_PREFIX

    reset_test_state
    set client [mqtt::new]

    mqtt::configure $client \
        -host $TEST_BROKER \
        -port $TEST_PORT \
        -client_id "${TEST_PREFIX}_sub_recv" \
        -on_connect test_on_connect \
        -on_error test_on_error

    mqtt::connect $client
    wait_for {$::test_connected == 1} 15000

    # Subscribe
    set topic "${TEST_PREFIX}/test/pubsub"
    mqtt::subscribe $client $topic test_on_message -qos 1

    # Wait for subscription to be established
    after 1000
    update

    # Publish to the topic
    set test_msg "Hello from integration test [clock milliseconds]"
    mqtt::publish $client $topic $test_msg -qos 1

    # Wait for message
    wait_for {$::test_received_message ne ""} 10000

    assert_equal $topic $::test_received_topic "Should receive on correct topic"
    assert_equal $test_msg $::test_received_message "Should receive correct message"

    mqtt::disconnect $client
    mqtt::destroy $client
}

test "integration: wildcard subscription" {
    global TEST_BROKER TEST_PORT TEST_PREFIX

    reset_test_state
    set client [mqtt::new]

    mqtt::configure $client \
        -host $TEST_BROKER \
        -port $TEST_PORT \
        -client_id "${TEST_PREFIX}_wildcard" \
        -on_connect test_on_connect \
        -on_error test_on_error

    mqtt::connect $client
    wait_for {$::test_connected == 1} 15000

    # Subscribe with wildcard
    mqtt::subscribe $client "${TEST_PREFIX}/wildcard/+" test_on_message -qos 1

    after 1000
    update

    # Publish to multiple topics
    mqtt::publish $client "${TEST_PREFIX}/wildcard/a" "msg_a" -qos 1
    mqtt::publish $client "${TEST_PREFIX}/wildcard/b" "msg_b" -qos 1

    # Wait for messages
    after 3000
    update

    assert_gt [llength $::test_messages] 0 "Should receive at least one message"

    mqtt::disconnect $client
    mqtt::destroy $client
}

test "integration: unsubscribe" {
    global TEST_BROKER TEST_PORT TEST_PREFIX

    reset_test_state
    set client [mqtt::new]

    mqtt::configure $client \
        -host $TEST_BROKER \
        -port $TEST_PORT \
        -client_id "${TEST_PREFIX}_unsub" \
        -on_connect test_on_connect \
        -on_error test_on_error

    mqtt::connect $client
    wait_for {$::test_connected == 1} 15000

    set topic "${TEST_PREFIX}/unsub/test"

    # Subscribe
    mqtt::subscribe $client $topic test_on_message -qos 1
    after 1000
    update

    # Publish and verify receipt
    mqtt::publish $client $topic "before unsub" -qos 1
    after 2000
    update
    set count_before [llength $::test_messages]

    # Unsubscribe
    mqtt::unsubscribe $client $topic
    after 1000
    update

    assert_gt $count_before 0 "Should have received message before unsub"

    mqtt::disconnect $client
    mqtt::destroy $client
}

# =============================================================================
# QoS 2 Tests
# =============================================================================

test "integration: publish QoS 2" {
    global TEST_BROKER TEST_PORT TEST_PREFIX

    reset_test_state
    set client [mqtt::new]

    mqtt::configure $client \
        -host $TEST_BROKER \
        -port $TEST_PORT \
        -client_id "${TEST_PREFIX}_pub_qos2" \
        -on_connect test_on_connect \
        -on_error test_on_error

    mqtt::connect $client
    wait_for {$::test_connected == 1} 15000

    # QoS 2 publish with callback
    mqtt::publish $client "${TEST_PREFIX}/test/qos2" "exactly once message" \
        -qos 2 \
        -callback test_on_delivered

    # Wait for complete QoS 2 flow
    wait_for {$::test_delivered == 1} 10000

    assert_equal 1 $::test_delivered "QoS 2 delivery should complete"

    mqtt::disconnect $client
    mqtt::destroy $client
}

# =============================================================================
# Keep-Alive Tests
# =============================================================================

test "integration: keep-alive ping" {
    global TEST_BROKER TEST_PORT TEST_PREFIX

    reset_test_state
    set client [mqtt::new]

    mqtt::configure $client \
        -host $TEST_BROKER \
        -port $TEST_PORT \
        -client_id "${TEST_PREFIX}_keepalive" \
        -keep_alive 5 \
        -on_connect test_on_connect \
        -on_error test_on_error

    mqtt::connect $client
    wait_for {$::test_connected == 1} 15000

    # Wait longer than keep-alive interval
    # Client should send PINGREQ automatically
    after 7000
    update

    # Should still be connected
    assert_true [mqtt::is_connected $client] "Should remain connected after keep-alive"

    mqtt::disconnect $client
    mqtt::destroy $client
}

# =============================================================================
# Error Handling Tests
# =============================================================================

test "integration: connection to invalid port" {
    reset_test_state
    set client [mqtt::new]

    mqtt::configure $client \
        -host "test.mosquitto.org" \
        -port 9999 \
        -on_connect test_on_connect \
        -on_error test_on_error

    mqtt::connect $client

    # Wait for error or timeout
    after 8000
    update

    # Should have received error or connection should have failed
    set has_error [expr {$::test_error ne "" || $::test_connected == -1}]
    assert_true $has_error "Should receive error for invalid port"

    mqtt::destroy $client
}

# =============================================================================
# Multiple Subscribers Tests
# =============================================================================

test "integration: multiple subscribers same topic" {
    global TEST_BROKER TEST_PORT TEST_PREFIX

    reset_test_state

    set ::msg1 ""
    set ::msg2 ""

    proc on_msg1 {topic message qos retain properties} {
        set ::msg1 $message
    }

    proc on_msg2 {topic message qos retain properties} {
        set ::msg2 $message
    }

    set ::connected1 0
    set ::connected2 0

    proc on_connect1 {connack} {
        set ::connected1 1
    }

    proc on_connect2 {connack} {
        set ::connected2 1
    }

    set client1 [mqtt::new]
    set client2 [mqtt::new]

    mqtt::configure $client1 \
        -host $TEST_BROKER \
        -port $TEST_PORT \
        -client_id "${TEST_PREFIX}_multi_sub1" \
        -on_connect on_connect1 \
        -on_error test_on_error

    mqtt::configure $client2 \
        -host $TEST_BROKER \
        -port $TEST_PORT \
        -client_id "${TEST_PREFIX}_multi_sub2" \
        -on_connect on_connect2 \
        -on_error test_on_error

    mqtt::connect $client1
    mqtt::connect $client2

    wait_for {$::connected1 == 1} 15000
    wait_for {$::connected2 == 1} 15000

    set topic "${TEST_PREFIX}/multi/sub"

    mqtt::subscribe $client1 $topic on_msg1 -qos 1
    mqtt::subscribe $client2 $topic on_msg2 -qos 1

    after 1000
    update

    # Publish from client1
    set test_message "broadcast [clock milliseconds]"
    mqtt::publish $client1 $topic $test_message -qos 1

    # Wait for messages
    wait_for {$::msg1 ne "" && $::msg2 ne ""} 10000

    assert_equal $test_message $::msg1 "Client 1 should receive message"
    assert_equal $test_message $::msg2 "Client 2 should receive message"

    mqtt::disconnect $client1
    mqtt::disconnect $client2
    mqtt::destroy $client1
    mqtt::destroy $client2
}

# =============================================================================
# Run Tests
# =============================================================================

puts ""
puts "MQTT Integration Tests"
puts "======================"
puts "Broker: $TEST_BROKER:$TEST_PORT"
puts "Test prefix: $TEST_PREFIX"
puts ""
puts "Note: These tests require network connectivity"
puts ""

set result [run_tests]

exit [expr {$result ? 0 : 1}]
