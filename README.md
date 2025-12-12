# mqtt-tcl

A pure TCL implementation of the MQTT protocol client library with support for MQTT 3.1.1, MQTT 5.0, and SSL/TLS connections.

## Features

- **MQTT 3.1.1 and MQTT 5.0** protocol support
- **All QoS levels** (0, 1, 2) with full acknowledgment flow
- **SSL/TLS** secure connections with certificate authentication
- **Last Will and Testament (LWT)** for connection status
- **Topic wildcards** (`+` and `#`) in subscriptions
- **Callbacks per topic** with multiple subscription support
- **Auto-reconnection** with configurable delay
- **Keep-alive** with automatic PING
- **Asynchronous** non-blocking operation
- **Pure TCL** implementation (no external dependencies except TLS for SSL)

## Requirements

- TCL 8.6 or later
- `tls` package (only for SSL/TLS connections)

### Installing Dependencies

```bash
# Debian/Ubuntu
sudo apt-get install tcl8.6 tcl-tls

# Fedora/RHEL
sudo dnf install tcl tcl-tls

# macOS (Homebrew)
brew install tcl-tk
```

## Installation

### Option 1: Set TCLLIBPATH

```bash
export TCLLIBPATH="/path/to/mqtt-tcl"
```

### Option 2: Add to auto_path in Script

```tcl
lappend auto_path /path/to/mqtt-tcl
package require mqtt
```

### Option 3: System-Wide Installation

```bash
# Copy to TCL library path
sudo cp -r mqtt /usr/share/tcltk/tcl8.6/
```

## Quick Start

```tcl
#!/usr/bin/env tclsh

lappend auto_path /path/to/mqtt-tcl
package require mqtt

# Callback for received messages
proc on_message {topic message qos retain properties} {
    puts "Received on $topic: $message"
}

# Callback when connected
proc on_connect {connack} {
    global client
    puts "Connected!"
    mqtt::subscribe $client "test/#" on_message -qos 1
    mqtt::publish $client "test/hello" "Hello MQTT!"
}

# Create and configure client
set client [mqtt::new \
    -host "test.mosquitto.org" \
    -port 1883 \
    -on_connect on_connect]

# Connect
mqtt::connect $client

# Run event loop
vwait forever
```

## Usage Examples

### Basic Publish/Subscribe

```tcl
package require mqtt

set client [mqtt::new]
mqtt::configure $client \
    -host "broker.example.com" \
    -port 1883

mqtt::configure $client -on_connect {
    mqtt::subscribe $client "sensors/#" on_sensor -qos 1
}

proc on_sensor {topic message qos retain properties} {
    puts "$topic = $message"
}

mqtt::connect $client
vwait forever
```

### SSL/TLS Connection

```tcl
mqtt::configure $client \
    -host "broker.example.com" \
    -port 8883 \
    -ssl 1 \
    -ssl_cafile "/path/to/ca.crt" \
    -ssl_require 1
```

### Client Certificate Authentication

```tcl
mqtt::configure $client \
    -ssl 1 \
    -ssl_cafile "/path/to/ca.crt" \
    -ssl_certfile "/path/to/client.crt" \
    -ssl_keyfile "/path/to/client.key"
```

### Last Will and Testament

```tcl
mqtt::configure $client \
    -will_topic "status/mydevice" \
    -will_message "offline" \
    -will_qos 1 \
    -will_retain 1
```

### MQTT 5.0

```tcl
mqtt::configure $client \
    -protocol_version 5 \
    -connect_properties {
        session_expiry_interval 3600
        receive_maximum 100
    }

mqtt::publish $client "data/sensor" $data \
    -qos 1 \
    -properties {
        content_type "application/json"
        message_expiry_interval 60
    }
```

### Auto-Reconnection

```tcl
mqtt::configure $client \
    -auto_reconnect 1 \
    -reconnect_delay 5000 \
    -clean_session 0
```

## API Reference

### Client Management

| Command | Description |
|---------|-------------|
| `mqtt::new ?options?` | Create new client |
| `mqtt::configure client options` | Configure client |
| `mqtt::cget client option` | Get option value |
| `mqtt::destroy client` | Destroy client |

### Connection

| Command | Description |
|---------|-------------|
| `mqtt::connect client` | Connect to broker |
| `mqtt::disconnect client` | Disconnect from broker |
| `mqtt::is_connected client` | Check connection status |

### Messaging

| Command | Description |
|---------|-------------|
| `mqtt::publish client topic message ?options?` | Publish message |
| `mqtt::subscribe client topic callback ?options?` | Subscribe to topic |
| `mqtt::unsubscribe client topics ?options?` | Unsubscribe from topics |

### Configuration Options

#### Connection
- `-host` - Broker hostname (default: "localhost")
- `-port` - Broker port (default: 1883)
- `-client_id` - Client identifier
- `-protocol_version` - MQTT version: 4 (3.1.1) or 5 (5.0)
- `-clean_session` - Start clean session (default: 1)
- `-keep_alive` - Keep-alive interval in seconds (default: 60)

#### Authentication
- `-username` - Username
- `-password` - Password

#### SSL/TLS
- `-ssl` - Enable SSL (default: 0)
- `-ssl_cafile` - CA certificate file
- `-ssl_certfile` - Client certificate file
- `-ssl_keyfile` - Client private key file
- `-ssl_require` - Require server verification (default: 1)

#### Last Will
- `-will_topic` - LWT topic
- `-will_message` - LWT message
- `-will_qos` - LWT QoS (default: 0)
- `-will_retain` - LWT retain flag (default: 0)

#### Callbacks
- `-on_connect` - Connection callback
- `-on_disconnect` - Disconnection callback
- `-on_message` - General message callback
- `-on_error` - Error callback

## Project Structure

```
mqtt-tcl/
├── README.md              # This file
├── mqtt/                  # Package directory
│   ├── pkgIndex.tcl       # Package index
│   ├── mqtt.tcl           # Main API
│   ├── mqtt_protocol.tcl  # Protocol encoding/decoding
│   └── mqtt_connection.tcl # Connection management
├── examples/              # Example scripts
│   ├── example.tcl        # Multiple examples
│   └── simple_pubsub.tcl  # Minimal example
└── docs/                  # Documentation
    ├── getting-started.md # Getting started guide
    ├── api-reference.md   # Complete API reference
    ├── ssl-configuration.md # SSL/TLS guide
    └── advanced-features.md # Advanced features guide
```

## Running Examples

```bash
cd mqtt-tcl/examples

# Run specific example (1-8)
tclsh example.tcl 1   # Basic connection
tclsh example.tcl 2   # SSL connection
tclsh example.tcl 3   # Last Will and Testament
tclsh example.tcl 4   # Wildcard subscriptions
tclsh example.tcl 5   # QoS 2
tclsh example.tcl 6   # MQTT 5.0
tclsh example.tcl 7   # Auto-reconnect
tclsh example.tcl 8   # Sensor simulation

# Simple example
tclsh simple_pubsub.tcl
```

## Documentation

- [Getting Started](docs/getting-started.md) - Installation and basic usage
- [API Reference](docs/api-reference.md) - Complete API documentation
- [SSL Configuration](docs/ssl-configuration.md) - Secure connections guide
- [Advanced Features](docs/advanced-features.md) - QoS, LWT, MQTT 5.0, etc.

## Testing with Public Brokers

These public MQTT brokers can be used for testing:

| Broker | Host | TCP Port | TLS Port |
|--------|------|----------|----------|
| Eclipse Mosquitto | test.mosquitto.org | 1883 | 8883 |
| HiveMQ | broker.hivemq.com | 1883 | 8883 |
| EMQX | broker.emqx.io | 1883 | 8883 |

## License

MIT License

## Contributing

Contributions are welcome! Please feel free to submit issues and pull requests.

## Changelog

### Version 1.0

- Initial release
- MQTT 3.1.1 and 5.0 support
- QoS 0, 1, 2 support
- SSL/TLS support
- Last Will and Testament
- Auto-reconnection
- Topic wildcards
