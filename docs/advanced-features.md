# Advanced Features

This guide covers advanced features of the mqtt-tcl library.

## Table of Contents

- [Quality of Service (QoS)](#quality-of-service-qos)
- [Last Will and Testament (LWT)](#last-will-and-testament-lwt)
- [Retained Messages](#retained-messages)
- [Topic Wildcards](#topic-wildcards)
- [Session Management](#session-management)
- [Auto-Reconnection](#auto-reconnection)
- [MQTT 5.0 Features](#mqtt-50-features)
- [Multiple Clients](#multiple-clients)
- [Binary Messages](#binary-messages)

## Quality of Service (QoS)

MQTT supports three QoS levels for message delivery guarantees.

### QoS 0 - At Most Once

Messages are delivered at most once. No acknowledgment or retry.

```tcl
# Fire and forget
mqtt::publish $client "sensors/temp" "25.5" -qos 0
```

**Use when:**
- Data loss is acceptable
- Sending frequently updated data (latest value matters)
- Network is reliable
- Minimal overhead is desired

### QoS 1 - At Least Once

Messages are delivered at least once. May result in duplicates.

```tcl
# Guaranteed delivery
mqtt::publish $client "events/alert" "fire_alarm" -qos 1

# With delivery confirmation
mqtt::publish $client "events/alert" "fire_alarm" \
    -qos 1 \
    -callback on_delivered

proc on_delivered {response} {
    puts "Message delivered! Packet ID: [dict get $response packet_id]"
}
```

**Use when:**
- Every message must be delivered
- Duplicates can be handled
- Moderate overhead is acceptable

### QoS 2 - Exactly Once

Messages are delivered exactly once. Highest overhead.

```tcl
# Exactly once delivery
mqtt::publish $client "billing/transaction" $transaction_data \
    -qos 2 \
    -callback on_qos2_complete

proc on_qos2_complete {response} {
    puts "Transaction confirmed delivered exactly once"
}

# Subscribe with QoS 2
mqtt::subscribe $client "billing/#" on_billing -qos 2
```

**Use when:**
- Duplicates are not acceptable (financial transactions, etc.)
- Message must arrive exactly once
- Higher latency is acceptable

### QoS Comparison

| Aspect | QoS 0 | QoS 1 | QoS 2 |
|--------|-------|-------|-------|
| Delivery | At most once | At least once | Exactly once |
| Duplicates | No | Possible | No |
| Packets | 1 | 2 | 4 |
| Latency | Lowest | Medium | Highest |
| Use Case | Sensors | Events | Transactions |

## Last Will and Testament (LWT)

LWT allows the broker to publish a message on behalf of a client that disconnects unexpectedly.

### Basic LWT

```tcl
mqtt::configure $client \
    -will_topic "clients/mydevice/status" \
    -will_message "offline" \
    -will_qos 1 \
    -will_retain 1

mqtt::connect $client
```

### Online/Offline Status Pattern

```tcl
proc on_connect {connack} {
    global client
    # Publish "online" status when connected
    mqtt::publish $client "clients/mydevice/status" "online" \
        -qos 1 -retain 1
}

# Configure LWT for "offline" when disconnected unexpectedly
mqtt::configure $client \
    -will_topic "clients/mydevice/status" \
    -will_message "offline" \
    -will_qos 1 \
    -will_retain 1 \
    -on_connect on_connect
```

### LWT with JSON Payload

```tcl
set will_payload [format {{"status":"offline","timestamp":%d}} [clock seconds]]

mqtt::configure $client \
    -will_topic "devices/sensor1/status" \
    -will_message $will_payload \
    -will_qos 1 \
    -will_retain 1
```

### MQTT 5.0 LWT Properties

```tcl
mqtt::configure $client \
    -will_topic "devices/sensor1/status" \
    -will_message "offline" \
    -will_properties {
        will_delay_interval 30
        message_expiry_interval 3600
        content_type "text/plain"
    }
```

## Retained Messages

Retained messages are stored by the broker and sent to new subscribers immediately.

### Publishing Retained Messages

```tcl
# Set retained message
mqtt::publish $client "config/settings" $settings_json \
    -qos 1 -retain 1

# Clear retained message (publish empty with retain)
mqtt::publish $client "config/settings" "" -retain 1
```

### Use Cases

- **Device Status:** Store online/offline status
- **Configuration:** Store current configuration
- **Last Known Value:** Store most recent sensor reading

### Handling Retained Messages

```tcl
proc on_message {topic message qos retain properties} {
    if {$retain} {
        puts "Retained message (historical): $message"
    } else {
        puts "Live message: $message"
    }
}
```

## Topic Wildcards

### Single-Level Wildcard (+)

Matches exactly one topic level:

```tcl
# Matches: sensors/room1/temp, sensors/room2/temp
# Does NOT match: sensors/temp, sensors/room1/sub/temp
mqtt::subscribe $client "sensors/+/temp" on_temp -qos 1
```

### Multi-Level Wildcard (#)

Matches any number of topic levels (must be last):

```tcl
# Matches: home/lights, home/lights/kitchen, home/lights/bedroom/main
mqtt::subscribe $client "home/lights/#" on_lights -qos 1

# Subscribe to everything
mqtt::subscribe $client "#" on_all_messages -qos 0
```

### Combining Wildcards

```tcl
# Matches: sensors/building1/floor1/temp, sensors/building2/floor5/temp
mqtt::subscribe $client "sensors/+/+/temp" on_temp -qos 1
```

### Topic Design Best Practices

```
# Hierarchical structure
building/floor/room/device/measurement

# Examples
office/floor3/room301/thermostat/temperature
office/floor3/room301/thermostat/humidity
office/floor3/room301/light/status

# Subscribe to all devices in a room
mqtt::subscribe $client "office/floor3/room301/#" on_room_event

# Subscribe to all temperatures
mqtt::subscribe $client "office/+/+/+/temperature" on_temperature
```

## Session Management

### Clean Session

```tcl
# Clean session - start fresh (default)
mqtt::configure $client -clean_session 1

# Persistent session - restore subscriptions
mqtt::configure $client -clean_session 0
```

### Session Present Flag

```tcl
proc on_connect {connack} {
    set session_present [dict get $connack session_present]

    if {$session_present} {
        puts "Session restored - subscriptions intact"
    } else {
        puts "New session - need to resubscribe"
        # Resubscribe to topics
        global client
        mqtt::subscribe $client "my/topics/#" on_message -qos 1
    }
}
```

### MQTT 5.0 Session Expiry

```tcl
mqtt::configure $client \
    -protocol_version 5 \
    -clean_session 0 \
    -connect_properties {
        session_expiry_interval 3600
    }
```

## Auto-Reconnection

### Basic Auto-Reconnect

```tcl
mqtt::configure $client \
    -auto_reconnect 1 \
    -reconnect_delay 5000
```

### Handling Reconnection Events

```tcl
proc on_disconnect {reason} {
    puts "Disconnected: $reason"
    puts "Will attempt reconnection..."
}

proc on_connect {connack} {
    puts "Connected!"
    set session_present [dict get $connack session_present]

    if {!$session_present} {
        # Resubscribe after reconnection
        global client
        mqtt::subscribe $client "my/topics" on_message -qos 1
    }
}

mqtt::configure $client \
    -auto_reconnect 1 \
    -reconnect_delay 5000 \
    -clean_session 0 \
    -on_connect on_connect \
    -on_disconnect on_disconnect
```

### Custom Reconnection Logic

```tcl
proc on_disconnect {reason} {
    puts "Disconnected: $reason"
    # Implement custom backoff
    after 1000 attempt_reconnect
}

proc attempt_reconnect {} {
    global client reconnect_attempts

    incr reconnect_attempts
    set delay [expr {min(30000, 1000 * $reconnect_attempts)}]

    puts "Reconnection attempt $reconnect_attempts (delay: ${delay}ms)"

    if {[catch {mqtt::connect $client} err]} {
        puts "Reconnect failed: $err"
        after $delay attempt_reconnect
    }
}

set reconnect_attempts 0
mqtt::configure $client \
    -auto_reconnect 0 \
    -on_disconnect on_disconnect
```

## MQTT 5.0 Features

### Enable MQTT 5.0

```tcl
mqtt::configure $client -protocol_version 5
```

### Connect Properties

```tcl
mqtt::configure $client \
    -protocol_version 5 \
    -connect_properties {
        session_expiry_interval 3600
        receive_maximum 100
        maximum_packet_size 1048576
        topic_alias_maximum 10
        request_response_information 1
        user_property {app_name "MyApp" app_version "1.0"}
    }
```

### Publish with Properties

```tcl
mqtt::publish $client "data/sensor" $json_data \
    -qos 1 \
    -properties {
        content_type "application/json"
        message_expiry_interval 300
        response_topic "response/sensor/123"
        correlation_data "req-12345"
        user_property {source "sensor_node_1"}
    }
```

### Request-Response Pattern

```tcl
# Requester
proc send_request {client request_data} {
    set correlation_id [format "req-%d" [clock milliseconds]]

    # Subscribe to response topic
    mqtt::subscribe $client "response/myid" on_response -qos 1

    # Send request
    mqtt::publish $client "request/service" $request_data \
        -qos 1 \
        -properties [list \
            response_topic "response/myid" \
            correlation_data $correlation_id]

    return $correlation_id
}

proc on_response {topic message qos retain properties} {
    if {[dict exists $properties correlation_data]} {
        set corr_id [dict get $properties correlation_data]
        puts "Response for $corr_id: $message"
    }
}

# Responder
proc on_request {topic message qos retain properties} {
    if {[dict exists $properties response_topic]} {
        set response_topic [dict get $properties response_topic]
        set corr_data ""
        if {[dict exists $properties correlation_data]} {
            set corr_data [dict get $properties correlation_data]
        }

        # Process request and send response
        set response [process_request $message]

        global client
        mqtt::publish $client $response_topic $response \
            -qos 1 \
            -properties [list correlation_data $corr_data]
    }
}
```

### Reading Server Properties

```tcl
proc on_connect {connack} {
    if {[dict exists $connack properties]} {
        set props [dict get $connack properties]

        if {[dict exists $props topic_alias_maximum]} {
            puts "Server supports [dict get $props topic_alias_maximum] topic aliases"
        }

        if {[dict exists $props maximum_qos]} {
            puts "Server maximum QoS: [dict get $props maximum_qos]"
        }

        if {[dict exists $props retain_available]} {
            if {![dict get $props retain_available]} {
                puts "Warning: Server does not support retained messages"
            }
        }
    }
}
```

## Multiple Clients

You can create multiple client instances for different purposes:

```tcl
# Publisher client
set publisher [mqtt::new]
mqtt::configure $publisher \
    -host "broker.example.com" \
    -client_id "my_app_publisher"

# Subscriber client
set subscriber [mqtt::new]
mqtt::configure $subscriber \
    -host "broker.example.com" \
    -client_id "my_app_subscriber"

# Connect both
mqtt::connect $publisher
mqtt::connect $subscriber
```

## Binary Messages

MQTT supports binary payloads:

```tcl
# Publish binary data
set binary_data [binary format c* {0x01 0x02 0x03 0x04}]
mqtt::publish $client "data/binary" $binary_data -qos 1

# Read file and publish
set fp [open "image.png" rb]
set image_data [read $fp]
close $fp
mqtt::publish $client "images/photo" $image_data -qos 1

# Receive binary data
proc on_binary {topic message qos retain properties} {
    # Save to file
    set fp [open "received.bin" wb]
    puts -nonewline $fp $message
    close $fp

    # Or process bytes
    binary scan $message c* bytes
    puts "Received [llength $bytes] bytes"
}
```

## Performance Tips

1. **Use QoS 0** when possible for high-frequency data
2. **Batch messages** instead of many small publishes
3. **Use topic aliases** (MQTT 5.0) for frequently used topics
4. **Set appropriate keep-alive** - longer for stable connections
5. **Use clean session** if subscriptions don't need persistence
6. **Handle callbacks quickly** - offload heavy processing
