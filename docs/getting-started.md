# Getting Started with mqtt-tcl

This guide will help you get started with the mqtt-tcl library for TCL.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Installation](#installation)
- [Quick Start](#quick-start)
- [Basic Concepts](#basic-concepts)
- [Your First MQTT Client](#your-first-mqtt-client)

## Prerequisites

Before using mqtt-tcl, ensure you have:

- **TCL 8.6 or later** installed on your system
- **tcl-tls package** (only required for SSL/TLS connections)

### Installing Prerequisites

#### Debian/Ubuntu

```bash
sudo apt-get install tcl8.6 tcl-tls
```

#### Fedora/RHEL

```bash
sudo dnf install tcl tcl-tls
```

#### macOS (with Homebrew)

```bash
brew install tcl-tk
# tcl-tls may need to be built from source or installed via teapot
```

#### Windows

Download TCL from [ActiveTcl](https://www.activestate.com/products/tcl/) or [Magicsplat](https://www.magicsplat.com/tcl-installer/).

## Installation

### Method 1: Clone the Repository

```bash
git clone https://github.com/your-repo/mqtt-tcl.git
cd mqtt-tcl
```

### Method 2: Download and Extract

Download the latest release and extract it to your desired location.

### Setting Up the Package Path

There are several ways to make the mqtt package available to TCL:

#### Option A: Set TCLLIBPATH Environment Variable

```bash
export TCLLIBPATH="/path/to/mqtt-tcl"
```

Add this to your `.bashrc` or `.zshrc` for permanent configuration.

#### Option B: Add to auto_path in Your Script

```tcl
lappend auto_path /path/to/mqtt-tcl
package require mqtt
```

#### Option C: Install System-Wide

Copy the `mqtt` directory to your TCL library path:

```bash
# Find your TCL library path
tclsh -c 'puts $tcl_library'

# Copy the package
sudo cp -r mqtt /usr/share/tcltk/tcl8.6/
```

## Quick Start

Here's the simplest possible example to connect to an MQTT broker:

```tcl
#!/usr/bin/env tclsh

# Add mqtt-tcl to path (adjust path as needed)
lappend auto_path /path/to/mqtt-tcl
package require mqtt

# Create client
set client [mqtt::new -host "test.mosquitto.org" -port 1883]

# Set up callbacks
mqtt::configure $client \
    -on_connect {puts "Connected!"} \
    -on_error {puts "Error: $error"}

# Connect
mqtt::connect $client

# Run event loop
vwait forever
```

## Basic Concepts

### MQTT Protocol

MQTT (Message Queuing Telemetry Transport) is a lightweight publish-subscribe messaging protocol designed for constrained devices and low-bandwidth networks.

Key concepts:

- **Broker**: Central server that receives and distributes messages
- **Client**: Any device that connects to the broker
- **Topic**: Named channel for messages (e.g., `sensors/temperature`)
- **Publish**: Send a message to a topic
- **Subscribe**: Register interest in receiving messages from topics
- **QoS**: Quality of Service levels (0, 1, 2)

### Topics and Wildcards

Topics are hierarchical strings separated by `/`:

```
home/living_room/temperature
home/bedroom/temperature
sensors/outdoor/humidity
```

Wildcards allow subscribing to multiple topics:

- `+` (single-level): Matches one level
  - `home/+/temperature` matches `home/living_room/temperature` and `home/bedroom/temperature`
- `#` (multi-level): Matches any number of levels
  - `home/#` matches all topics starting with `home/`

### Quality of Service (QoS)

| QoS Level | Name | Description |
|-----------|------|-------------|
| 0 | At most once | Fire and forget, no acknowledgment |
| 1 | At least once | Message delivered at least once, may duplicate |
| 2 | Exactly once | Message delivered exactly once (highest overhead) |

## Your First MQTT Client

Let's build a complete MQTT client step by step:

### Step 1: Create the Client

```tcl
package require mqtt

set client [mqtt::new]
```

### Step 2: Configure Connection Settings

```tcl
mqtt::configure $client \
    -host "test.mosquitto.org" \
    -port 1883 \
    -client_id "my_tcl_client" \
    -keep_alive 60
```

### Step 3: Define Callbacks

```tcl
# Called when connection is established
proc on_connect {connack} {
    global client
    puts "Connected!"

    # Subscribe to a topic
    mqtt::subscribe $client "my/topic" on_message -qos 1
}

# Called when a message is received
proc on_message {topic message qos retain properties} {
    puts "Received on $topic: $message"
}

# Called on errors
proc on_error {error} {
    puts "Error: $error"
}

mqtt::configure $client \
    -on_connect on_connect \
    -on_message on_message \
    -on_error on_error
```

### Step 4: Connect and Run

```tcl
mqtt::connect $client
vwait forever
```

### Step 5: Publishing Messages

Once connected, you can publish messages:

```tcl
mqtt::publish $client "my/topic" "Hello, World!" -qos 1
```

### Complete Example

```tcl
#!/usr/bin/env tclsh

lappend auto_path /path/to/mqtt-tcl
package require mqtt

# Callbacks
proc on_connect {connack} {
    global client
    puts "Connected!"
    mqtt::subscribe $client "test/#" on_message -qos 1

    # Publish a test message
    mqtt::publish $client "test/hello" "Hello from TCL!"
}

proc on_message {topic message qos retain properties} {
    puts "[$topic] $message"
}

proc on_disconnect {reason} {
    puts "Disconnected: $reason"
}

proc on_error {error} {
    puts "Error: $error"
    exit 1
}

# Create and configure client
set client [mqtt::new]
mqtt::configure $client \
    -host "test.mosquitto.org" \
    -port 1883 \
    -client_id "tcl_tutorial_[clock milliseconds]" \
    -on_connect on_connect \
    -on_message on_message \
    -on_disconnect on_disconnect \
    -on_error on_error

# Connect
puts "Connecting..."
mqtt::connect $client

# Run event loop
vwait forever
```

## Next Steps

- Read the [API Reference](api-reference.md) for complete documentation
- Explore [SSL/TLS Configuration](ssl-configuration.md) for secure connections
- Learn about [Advanced Features](advanced-features.md) like QoS 2 and MQTT 5.0
- Check the [Examples](../examples/) directory for more code samples
