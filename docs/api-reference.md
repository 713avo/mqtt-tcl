# API Reference

Complete API reference for the mqtt-tcl library.

## Table of Contents

- [Package Loading](#package-loading)
- [Client Management](#client-management)
  - [mqtt::new](#mqttnew)
  - [mqtt::configure](#mqttconfigure)
  - [mqtt::cget](#mqttcget)
  - [mqtt::destroy](#mqttdestroy)
- [Connection](#connection)
  - [mqtt::connect](#mqttconnect)
  - [mqtt::disconnect](#mqttdisconnect)
  - [mqtt::is_connected](#mqttis_connected)
- [Messaging](#messaging)
  - [mqtt::publish](#mqttpublish)
  - [mqtt::subscribe](#mqttsubscribe)
  - [mqtt::unsubscribe](#mqttunsubscribe)
- [Configuration Options](#configuration-options)
- [Callbacks](#callbacks)
- [Error Handling](#error-handling)

---

## Package Loading

```tcl
package require mqtt
```

The mqtt package requires TCL 8.6 or later. For SSL/TLS support, the `tls` package must also be available.

---

## Client Management

### mqtt::new

Creates a new MQTT client instance.

**Syntax:**

```tcl
mqtt::new ?-option value ...?
```

**Parameters:**

All parameters are optional and can be set later with `mqtt::configure`.

**Returns:**

A client identifier string (e.g., `mqtt_client_1`) used for all subsequent operations.

**Example:**

```tcl
# Create with default settings
set client [mqtt::new]

# Create with initial configuration
set client [mqtt::new \
    -host "broker.example.com" \
    -port 1883 \
    -client_id "my_client"]
```

---

### mqtt::configure

Configures client options.

**Syntax:**

```tcl
mqtt::configure client_id ?-option value ...?
```

**Parameters:**

- `client_id` - Client identifier returned by `mqtt::new`
- `-option value` - One or more option-value pairs

**Options:**

See [Configuration Options](#configuration-options) for the complete list.

**Example:**

```tcl
mqtt::configure $client \
    -host "broker.example.com" \
    -port 8883 \
    -ssl 1 \
    -username "user" \
    -password "secret"
```

---

### mqtt::cget

Gets the value of a configuration option.

**Syntax:**

```tcl
mqtt::cget client_id option
```

**Parameters:**

- `client_id` - Client identifier
- `option` - Option name (with or without leading `-`)

**Returns:**

The current value of the specified option.

**Example:**

```tcl
set host [mqtt::cget $client -host]
set port [mqtt::cget $client port]
```

---

### mqtt::destroy

Destroys a client instance and releases all resources.

**Syntax:**

```tcl
mqtt::destroy client_id
```

**Parameters:**

- `client_id` - Client identifier to destroy

**Notes:**

- Automatically disconnects if still connected
- Cancels all pending timers
- Removes all subscriptions

**Example:**

```tcl
mqtt::destroy $client
```

---

## Connection

### mqtt::connect

Connects to the MQTT broker.

**Syntax:**

```tcl
mqtt::connect client_id ?-option value ...?
```

**Parameters:**

- `client_id` - Client identifier
- `-option value` - Optional configuration options to apply before connecting

**Notes:**

- Connection is asynchronous; use the `-on_connect` callback to know when connected
- If `client_id` is not set, a random one is generated
- The connection process:
  1. TCP/TLS socket is opened
  2. MQTT CONNECT packet is sent
  3. CONNACK is received
  4. `-on_connect` callback is invoked

**Example:**

```tcl
mqtt::connect $client

# Or with additional options
mqtt::connect $client -username "user" -password "pass"
```

---

### mqtt::disconnect

Disconnects from the MQTT broker gracefully.

**Syntax:**

```tcl
mqtt::disconnect client_id ?-option value ...?
```

**Parameters:**

- `client_id` - Client identifier
- `-reason_code code` - MQTT 5.0 reason code (default: 0)
- `-properties dict` - MQTT 5.0 properties

**Notes:**

- Sends DISCONNECT packet before closing connection
- Stops keep-alive timer
- Cancels auto-reconnect if enabled

**Example:**

```tcl
mqtt::disconnect $client

# MQTT 5.0 with reason code
mqtt::disconnect $client -reason_code 0x04
```

---

### mqtt::is_connected

Checks if the client is currently connected.

**Syntax:**

```tcl
mqtt::is_connected client_id
```

**Returns:**

- `1` if connected
- `0` if not connected

**Example:**

```tcl
if {[mqtt::is_connected $client]} {
    mqtt::publish $client "topic" "message"
}
```

---

## Messaging

### mqtt::publish

Publishes a message to a topic.

**Syntax:**

```tcl
mqtt::publish client_id topic message ?-option value ...?
```

**Parameters:**

- `client_id` - Client identifier
- `topic` - Topic string to publish to
- `message` - Message payload (can be binary data)

**Options:**

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `-qos` | Integer | 0 | Quality of Service (0, 1, or 2) |
| `-retain` | Boolean | 0 | Retain flag |
| `-callback` | Script | "" | Callback for delivery confirmation (QoS > 0) |
| `-properties` | Dict | {} | MQTT 5.0 properties |

**Returns:**

Packet identifier for QoS > 0, or 0 for QoS 0.

**Example:**

```tcl
# Simple publish (QoS 0)
mqtt::publish $client "sensors/temp" "25.5"

# With QoS 1
mqtt::publish $client "sensors/temp" "25.5" -qos 1

# With retain flag
mqtt::publish $client "status/online" "1" -qos 1 -retain 1

# With delivery callback
mqtt::publish $client "important/data" "value" \
    -qos 2 \
    -callback {puts "Delivery confirmed!"}

# MQTT 5.0 with properties
mqtt::publish $client "data/json" $json_data \
    -qos 1 \
    -properties {
        content_type "application/json"
        message_expiry_interval 3600
    }
```

---

### mqtt::subscribe

Subscribes to one or more topics.

**Syntax:**

```tcl
mqtt::subscribe client_id topic callback ?-option value ...?
```

**Parameters:**

- `client_id` - Client identifier
- `topic` - Topic filter (single string or list of strings)
- `callback` - Script to execute when messages arrive

**Options:**

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `-qos` | Integer | 0 | Maximum QoS level for subscription |
| `-ack_callback` | Script | "" | Callback when SUBACK is received |
| `-properties` | Dict | {} | MQTT 5.0 properties |

**Callback Signature:**

```tcl
proc callback {topic message qos retain properties} {
    # topic      - The topic the message was published to
    # message    - The message payload
    # qos        - QoS level of the message
    # retain     - Whether this is a retained message
    # properties - MQTT 5.0 properties (dict)
}
```

**Returns:**

Packet identifier.

**Example:**

```tcl
# Subscribe to single topic
proc on_temp {topic message qos retain properties} {
    puts "Temperature: $message"
}
mqtt::subscribe $client "sensors/temperature" on_temp -qos 1

# Subscribe with wildcards
mqtt::subscribe $client "sensors/+/temperature" on_temp -qos 1
mqtt::subscribe $client "home/#" on_home_event -qos 0

# Subscribe to multiple topics
mqtt::subscribe $client [list "topic1" "topic2" "topic3"] on_message -qos 1

# With acknowledgment callback
mqtt::subscribe $client "topic" on_message \
    -qos 1 \
    -ack_callback {puts "Subscription confirmed!"}
```

---

### mqtt::unsubscribe

Unsubscribes from one or more topics.

**Syntax:**

```tcl
mqtt::unsubscribe client_id topics ?-option value ...?
```

**Parameters:**

- `client_id` - Client identifier
- `topics` - Topic filter (single string or list of strings)

**Options:**

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `-callback` | Script | "" | Callback when UNSUBACK is received |
| `-properties` | Dict | {} | MQTT 5.0 properties |

**Returns:**

Packet identifier.

**Example:**

```tcl
mqtt::unsubscribe $client "sensors/temperature"

# Multiple topics
mqtt::unsubscribe $client [list "topic1" "topic2"]

# With callback
mqtt::unsubscribe $client "topic" -callback {puts "Unsubscribed!"}
```

---

## Configuration Options

### Connection Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `-host` | String | "localhost" | Broker hostname or IP |
| `-port` | Integer | 1883 | Broker port |
| `-client_id` | String | "" | Client identifier (auto-generated if empty) |
| `-protocol_version` | Integer | 4 | MQTT version (4 = 3.1.1, 5 = 5.0) |
| `-clean_session` | Boolean | 1 | Start with clean session |
| `-keep_alive` | Integer | 60 | Keep-alive interval in seconds |

### Authentication Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `-username` | String | "" | Username for authentication |
| `-password` | String | "" | Password for authentication |

### SSL/TLS Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `-ssl` | Boolean | 0 | Enable SSL/TLS |
| `-ssl_cafile` | String | "" | CA certificate file path |
| `-ssl_cadir` | String | "" | CA certificates directory |
| `-ssl_certfile` | String | "" | Client certificate file |
| `-ssl_keyfile` | String | "" | Client private key file |
| `-ssl_password` | String | "" | Private key password |
| `-ssl_require` | Boolean | 1 | Require server certificate verification |
| `-ssl_servername` | String | "" | SNI server name (defaults to host) |

### Last Will and Testament (LWT) Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `-will_topic` | String | "" | LWT topic |
| `-will_message` | String | "" | LWT message |
| `-will_qos` | Integer | 0 | LWT QoS level |
| `-will_retain` | Boolean | 0 | LWT retain flag |
| `-will_properties` | Dict | {} | LWT properties (MQTT 5.0) |

### Reconnection Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `-auto_reconnect` | Boolean | 0 | Enable automatic reconnection |
| `-reconnect_delay` | Integer | 5000 | Delay between reconnection attempts (ms) |

### MQTT 5.0 Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `-connect_properties` | Dict | {} | CONNECT packet properties |

### Callback Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `-on_connect` | Script | "" | Called when connected |
| `-on_disconnect` | Script | "" | Called when disconnected |
| `-on_message` | Script | "" | Called for all received messages |
| `-on_error` | Script | "" | Called on errors |

---

## Callbacks

### on_connect

Called when the MQTT connection is established.

**Signature:**

```tcl
proc on_connect {connack} {
    # connack is a dict containing:
    #   session_present - Boolean, whether session was restored
    #   reason_code     - Connection result code
    #   properties      - MQTT 5.0 properties (if applicable)
}
```

### on_disconnect

Called when the connection is closed.

**Signature:**

```tcl
proc on_disconnect {reason} {
    # reason - String describing why disconnected
}
```

### on_message

Called for every received message (in addition to topic-specific callbacks).

**Signature:**

```tcl
proc on_message {topic message qos retain properties} {
    # topic      - Topic string
    # message    - Message payload
    # qos        - QoS level
    # retain     - Retain flag
    # properties - MQTT 5.0 properties dict
}
```

### on_error

Called when an error occurs.

**Signature:**

```tcl
proc on_error {error} {
    # error - Error message string
}
```

---

## Error Handling

Errors are reported through:

1. **Exceptions** - Thrown for synchronous errors (e.g., invalid parameters)
2. **Callbacks** - The `-on_error` callback for asynchronous errors

### Common Errors

| Error | Cause |
|-------|-------|
| "Unknown MQTT client: X" | Invalid client identifier |
| "Not connected" | Operation requires active connection |
| "Unknown option: X" | Invalid configuration option |
| "Connection refused: X" | Broker rejected connection |

### Example Error Handling

```tcl
# Synchronous error handling
if {[catch {
    mqtt::publish $client "topic" "message"
} err]} {
    puts "Publish failed: $err"
}

# Asynchronous error handling
mqtt::configure $client -on_error {
    puts "MQTT Error: $error"
    # Optionally attempt recovery
}
```

---

## MQTT 5.0 Properties

### Connect Properties

```tcl
mqtt::configure $client -connect_properties {
    session_expiry_interval 3600
    receive_maximum 100
    maximum_packet_size 1048576
    topic_alias_maximum 10
    request_response_information 1
    request_problem_information 1
    user_property {key1 value1 key2 value2}
}
```

### Publish Properties

```tcl
mqtt::publish $client "topic" "message" -properties {
    payload_format_indicator 1
    message_expiry_interval 60
    content_type "application/json"
    response_topic "response/topic"
    correlation_data "request-123"
    user_property {custom1 value1}
}
```

### Common Property Names

| Property | Type | Description |
|----------|------|-------------|
| `session_expiry_interval` | Integer | Session lifetime in seconds |
| `receive_maximum` | Integer | Max concurrent QoS 1/2 messages |
| `maximum_packet_size` | Integer | Max packet size in bytes |
| `topic_alias_maximum` | Integer | Max topic aliases |
| `message_expiry_interval` | Integer | Message TTL in seconds |
| `content_type` | String | MIME content type |
| `response_topic` | String | Topic for request-response |
| `correlation_data` | Binary | Request-response correlation |
| `user_property` | List | Key-value pairs |
