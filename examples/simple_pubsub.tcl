#!/usr/bin/env tclsh
# simple_pubsub.tcl - Minimal MQTT publish/subscribe example
#
# Usage: tclsh simple_pubsub.tcl

# Setup package path
set script_dir [file dirname [file normalize [info script]]]
lappend auto_path [file dirname $script_dir]

package require mqtt

# Message callback
proc on_message {topic message qos retain properties} {
    puts "Received on '$topic': $message"
}

# Connection callback
proc on_connect {connack} {
    global client
    puts "Connected to broker!"

    # Subscribe to topic
    mqtt::subscribe $client "test/tcl/#" on_message -qos 1
    puts "Subscribed to test/tcl/#"

    # Publish a message after 1 second
    after 1000 {
        global client
        mqtt::publish $client "test/tcl/hello" "Hello MQTT from TCL!" -qos 1
        puts "Published message"
    }
}

# Error callback
proc on_error {error} {
    puts "Error: $error"
}

# Create and configure client
set client [mqtt::new \
    -host "test.mosquitto.org" \
    -port 1883 \
    -on_connect on_connect \
    -on_error on_error]

# Connect
puts "Connecting to test.mosquitto.org..."
mqtt::connect $client

# Run event loop
vwait forever
