#!/usr/bin/env tclsh
# example.tcl - MQTT Client Library Examples
#
# Before running, add the mqtt-tcl directory to your TCLLIBPATH:
#   export TCLLIBPATH="/path/to/mqtt-tcl"
#   tclsh example.tcl 1
#
# Or run from the examples directory:
#   tclsh example.tcl 1

# Add parent directory to auto_path for package loading
set script_dir [file dirname [file normalize [info script]]]
set package_dir [file dirname $script_dir]
lappend auto_path $package_dir

# Load the MQTT package
package require mqtt

# =============================================================================
# Example 1: Basic connection and subscription (no SSL)
# =============================================================================
proc example_basic {} {
    puts "=== Example 1: Basic MQTT Connection ==="

    # Create client
    set client [mqtt::new]

    # Configure connection
    mqtt::configure $client \
        -host "test.mosquitto.org" \
        -port 1883 \
        -client_id "tcl_example_[clock milliseconds]" \
        -clean_session 1 \
        -keep_alive 60

    # Set callbacks
    mqtt::configure $client \
        -on_connect on_connect_basic \
        -on_disconnect on_disconnect \
        -on_error on_error

    # Connect
    puts "Connecting to test.mosquitto.org:1883..."
    mqtt::connect $client

    # Run event loop (Ctrl+C to stop)
    vwait ::forever
}

proc on_connect_basic {connack} {
    puts "Connected! Session present: [dict get $connack session_present]"

    # Get client from global (for example purposes)
    upvar #0 client client

    # Subscribe to a test topic
    puts "Subscribing to tcl/mqtt/test..."
    mqtt::subscribe $client "tcl/mqtt/test" on_message -qos 1

    # Publish a test message
    after 1000 [list publish_test $client]
}

proc publish_test {client} {
    puts "Publishing test message..."
    mqtt::publish $client "tcl/mqtt/test" "Hello from TCL MQTT! [clock format [clock seconds]]" -qos 1
}

proc on_message {topic message qos retain properties} {
    puts ">>> Message received:"
    puts "    Topic: $topic"
    puts "    Message: $message"
    puts "    QoS: $qos"
    puts "    Retain: $retain"
}

proc on_disconnect {reason} {
    puts "Disconnected: $reason"
}

proc on_error {error} {
    puts "Error: $error"
}

# =============================================================================
# Example 2: SSL/TLS Connection
# =============================================================================
proc example_ssl {} {
    puts "=== Example 2: MQTT over SSL/TLS ==="

    # Create client
    set client [mqtt::new]

    # Configure SSL connection
    mqtt::configure $client \
        -host "test.mosquitto.org" \
        -port 8883 \
        -ssl 1 \
        -ssl_require 0 \
        -client_id "tcl_ssl_example_[clock milliseconds]" \
        -clean_session 1 \
        -keep_alive 60

    # With certificate verification (uncomment and adjust paths):
    # mqtt::configure $client \
    #     -ssl_cafile "/path/to/ca.crt" \
    #     -ssl_certfile "/path/to/client.crt" \
    #     -ssl_keyfile "/path/to/client.key" \
    #     -ssl_require 1

    # Set callbacks
    mqtt::configure $client \
        -on_connect on_connect_ssl \
        -on_disconnect on_disconnect \
        -on_error on_error

    # Connect
    puts "Connecting to test.mosquitto.org:8883 (SSL)..."
    mqtt::connect $client

    # Run event loop
    vwait ::forever
}

proc on_connect_ssl {connack} {
    puts "Connected via SSL! Session present: [dict get $connack session_present]"

    upvar #0 client client

    # Subscribe and publish
    mqtt::subscribe $client "tcl/mqtt/ssl/test" on_message -qos 1

    after 1000 {
        upvar #0 client client
        mqtt::publish $client "tcl/mqtt/ssl/test" "Secure message from TCL!" -qos 1
    }
}

# =============================================================================
# Example 3: Last Will and Testament (LWT)
# =============================================================================
proc example_lwt {} {
    puts "=== Example 3: Last Will and Testament ==="

    set client [mqtt::new]

    # Configure with LWT
    mqtt::configure $client \
        -host "test.mosquitto.org" \
        -port 1883 \
        -client_id "tcl_lwt_example_[clock milliseconds]" \
        -will_topic "tcl/mqtt/status/client1" \
        -will_message "Client disconnected unexpectedly" \
        -will_qos 1 \
        -will_retain 1

    mqtt::configure $client \
        -on_connect on_connect_lwt \
        -on_disconnect on_disconnect \
        -on_error on_error

    puts "Connecting with LWT configured..."
    mqtt::connect $client

    vwait ::forever
}

proc on_connect_lwt {connack} {
    puts "Connected with LWT!"

    upvar #0 client client

    # Publish online status
    mqtt::publish $client "tcl/mqtt/status/client1" "online" -qos 1 -retain 1

    puts "Published 'online' status. Kill the process to trigger LWT."
}

# =============================================================================
# Example 4: Multiple Subscriptions with Wildcards
# =============================================================================
proc example_wildcards {} {
    puts "=== Example 4: Wildcard Subscriptions ==="

    set client [mqtt::new]

    mqtt::configure $client \
        -host "test.mosquitto.org" \
        -port 1883 \
        -client_id "tcl_wildcard_[clock milliseconds]"

    mqtt::configure $client \
        -on_connect on_connect_wildcards \
        -on_disconnect on_disconnect \
        -on_error on_error

    puts "Connecting..."
    mqtt::connect $client

    vwait ::forever
}

proc on_connect_wildcards {connack} {
    puts "Connected!"

    upvar #0 client client

    # Subscribe with single-level wildcard (+)
    puts "Subscribing to sensors/+/temperature..."
    mqtt::subscribe $client "sensors/+/temperature" on_sensor_temp -qos 1

    # Subscribe with multi-level wildcard (#)
    puts "Subscribing to home/#..."
    mqtt::subscribe $client "home/#" on_home_event -qos 0

    # Publish test messages
    after 1000 {
        upvar #0 client client
        mqtt::publish $client "sensors/living_room/temperature" "22.5"
        mqtt::publish $client "sensors/bedroom/temperature" "20.1"
        mqtt::publish $client "home/lights/kitchen" "on"
        mqtt::publish $client "home/security/door/front" "closed"
    }
}

proc on_sensor_temp {topic message qos retain properties} {
    # Extract room from topic
    set parts [split $topic /]
    set room [lindex $parts 1]
    puts "Temperature in $room: ${message}C"
}

proc on_home_event {topic message qos retain properties} {
    puts "Home event - $topic: $message"
}

# =============================================================================
# Example 5: QoS 2 (Exactly Once)
# =============================================================================
proc example_qos2 {} {
    puts "=== Example 5: QoS 2 (Exactly Once Delivery) ==="

    set client [mqtt::new]

    mqtt::configure $client \
        -host "test.mosquitto.org" \
        -port 1883 \
        -client_id "tcl_qos2_[clock milliseconds]"

    mqtt::configure $client \
        -on_connect on_connect_qos2 \
        -on_disconnect on_disconnect \
        -on_error on_error

    puts "Connecting..."
    mqtt::connect $client

    vwait ::forever
}

proc on_connect_qos2 {connack} {
    puts "Connected!"

    upvar #0 client client

    # Subscribe with QoS 2
    mqtt::subscribe $client "tcl/mqtt/critical" on_critical_message -qos 2

    # Publish with QoS 2
    after 1000 {
        upvar #0 client client
        puts "Publishing critical message with QoS 2..."
        mqtt::publish $client "tcl/mqtt/critical" "Critical data: [clock milliseconds]" \
            -qos 2 \
            -callback on_publish_complete
    }
}

proc on_critical_message {topic message qos retain properties} {
    puts ">>> Critical message received (QoS $qos): $message"
}

proc on_publish_complete {response} {
    puts "Message delivery confirmed!"
}

# =============================================================================
# Example 6: MQTT 5.0 Features
# =============================================================================
proc example_mqtt5 {} {
    puts "=== Example 6: MQTT 5.0 Features ==="

    set client [mqtt::new]

    # Use MQTT 5.0
    mqtt::configure $client \
        -host "test.mosquitto.org" \
        -port 1883 \
        -protocol_version 5 \
        -client_id "tcl_mqtt5_[clock milliseconds]" \
        -connect_properties {
            session_expiry_interval 3600
            receive_maximum 100
        }

    mqtt::configure $client \
        -on_connect on_connect_mqtt5 \
        -on_disconnect on_disconnect \
        -on_error on_error

    puts "Connecting with MQTT 5.0..."
    mqtt::connect $client

    vwait ::forever
}

proc on_connect_mqtt5 {connack} {
    puts "Connected with MQTT 5.0!"

    if {[dict exists $connack properties]} {
        puts "Server properties: [dict get $connack properties]"
    }

    upvar #0 client client

    # Subscribe
    mqtt::subscribe $client "tcl/mqtt5/test" on_mqtt5_message -qos 1

    # Publish with MQTT 5.0 properties
    after 1000 {
        upvar #0 client client
        mqtt::publish $client "tcl/mqtt5/test" "MQTT 5.0 message" \
            -qos 1 \
            -properties {
                content_type "text/plain"
                message_expiry_interval 60
                user_property {key1 value1 key2 value2}
            }
    }
}

proc on_mqtt5_message {topic message qos retain properties} {
    puts ">>> MQTT 5.0 Message:"
    puts "    Topic: $topic"
    puts "    Message: $message"
    if {[dict size $properties] > 0} {
        puts "    Properties: $properties"
    }
}

# =============================================================================
# Example 7: Auto-reconnect
# =============================================================================
proc example_reconnect {} {
    puts "=== Example 7: Auto-reconnect ==="

    set client [mqtt::new]

    mqtt::configure $client \
        -host "test.mosquitto.org" \
        -port 1883 \
        -client_id "tcl_reconnect_[clock milliseconds]" \
        -clean_session 0 \
        -auto_reconnect 1 \
        -reconnect_delay 5000

    mqtt::configure $client \
        -on_connect on_connect_reconnect \
        -on_disconnect on_disconnect_reconnect \
        -on_error on_error

    puts "Connecting with auto-reconnect enabled..."
    mqtt::connect $client

    vwait ::forever
}

proc on_connect_reconnect {connack} {
    puts "Connected! (Session present: [dict get $connack session_present])"
    puts "Will auto-reconnect if connection is lost."

    upvar #0 client client
    mqtt::subscribe $client "tcl/mqtt/reconnect" on_message -qos 1
}

proc on_disconnect_reconnect {reason} {
    puts "Disconnected: $reason"
    puts "Attempting reconnection in 5 seconds..."
}

# =============================================================================
# Example 8: Simple sensor simulation
# =============================================================================
proc example_sensor {} {
    puts "=== Example 8: Sensor Simulation ==="

    set client [mqtt::new]

    mqtt::configure $client \
        -host "test.mosquitto.org" \
        -port 1883 \
        -client_id "tcl_sensor_[clock milliseconds]" \
        -will_topic "sensors/tcl_sensor/status" \
        -will_message "offline" \
        -will_qos 1 \
        -will_retain 1

    mqtt::configure $client \
        -on_connect on_connect_sensor \
        -on_disconnect on_disconnect \
        -on_error on_error

    puts "Connecting sensor..."
    mqtt::connect $client

    vwait ::forever
}

proc on_connect_sensor {connack} {
    puts "Sensor connected!"

    upvar #0 client client

    # Publish online status
    mqtt::publish $client "sensors/tcl_sensor/status" "online" -qos 1 -retain 1

    # Start publishing sensor data every 5 seconds
    publish_sensor_data $client
}

proc publish_sensor_data {client} {
    if {![mqtt::is_connected $client]} {
        return
    }

    # Simulate sensor readings
    set temperature [expr {20.0 + rand() * 10.0}]
    set humidity [expr {40.0 + rand() * 30.0}]

    set temp_str [format "%.1f" $temperature]
    set hum_str [format "%.1f" $humidity]

    mqtt::publish $client "sensors/tcl_sensor/temperature" $temp_str -qos 0
    mqtt::publish $client "sensors/tcl_sensor/humidity" $hum_str -qos 0

    puts "Published: temp=${temp_str}C, humidity=${hum_str}%"

    # Schedule next reading
    after 5000 [list publish_sensor_data $client]
}

# =============================================================================
# Main - Select which example to run
# =============================================================================
proc main {args} {
    if {[llength $args] == 0} {
        puts "MQTT TCL Client Examples"
        puts "========================"
        puts ""
        puts "Usage: tclsh example.tcl <example_number>"
        puts ""
        puts "Available examples:"
        puts "  1 - Basic connection and subscription"
        puts "  2 - SSL/TLS connection"
        puts "  3 - Last Will and Testament (LWT)"
        puts "  4 - Wildcard subscriptions"
        puts "  5 - QoS 2 (Exactly Once)"
        puts "  6 - MQTT 5.0 features"
        puts "  7 - Auto-reconnect"
        puts "  8 - Sensor simulation"
        puts ""
        puts "Example: tclsh example.tcl 1"
        return
    }

    set example [lindex $args 0]

    # Make client global for callbacks
    global client

    switch -exact $example {
        1 { set client [mqtt::new]; example_basic }
        2 { set client [mqtt::new]; example_ssl }
        3 { set client [mqtt::new]; example_lwt }
        4 { set client [mqtt::new]; example_wildcards }
        5 { set client [mqtt::new]; example_qos2 }
        6 { set client [mqtt::new]; example_mqtt5 }
        7 { set client [mqtt::new]; example_reconnect }
        8 { set client [mqtt::new]; example_sensor }
        default {
            puts "Unknown example: $example"
            puts "Run without arguments to see available examples."
        }
    }
}

# Run main with command line arguments
main {*}$argv
