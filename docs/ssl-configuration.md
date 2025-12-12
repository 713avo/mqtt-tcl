# SSL/TLS Configuration

This guide covers secure connections using SSL/TLS with mqtt-tcl.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Basic SSL Connection](#basic-ssl-connection)
- [Certificate Verification](#certificate-verification)
- [Client Certificates](#client-certificates)
- [Self-Signed Certificates](#self-signed-certificates)
- [Troubleshooting](#troubleshooting)

## Prerequisites

SSL/TLS support requires the TCL `tls` package:

```bash
# Debian/Ubuntu
sudo apt-get install tcl-tls

# Fedora/RHEL
sudo dnf install tcl-tls

# Check if installed
tclsh -c 'package require tls; puts [tls::version]'
```

## Basic SSL Connection

The simplest SSL connection with certificate verification disabled:

```tcl
package require mqtt

set client [mqtt::new]

mqtt::configure $client \
    -host "broker.example.com" \
    -port 8883 \
    -ssl 1 \
    -ssl_require 0

mqtt::connect $client
```

**Important:** Disabling certificate verification (`-ssl_require 0`) is insecure and should only be used for testing.

## Certificate Verification

### Using System CA Certificates

Most systems have a bundle of trusted CA certificates. The TLS package usually finds these automatically:

```tcl
mqtt::configure $client \
    -host "broker.example.com" \
    -port 8883 \
    -ssl 1 \
    -ssl_require 1
```

### Using a Custom CA Certificate

If your broker uses a certificate signed by a specific CA:

```tcl
mqtt::configure $client \
    -host "broker.example.com" \
    -port 8883 \
    -ssl 1 \
    -ssl_cafile "/path/to/ca-certificate.crt" \
    -ssl_require 1
```

### Using a CA Directory

For multiple CA certificates:

```tcl
mqtt::configure $client \
    -ssl 1 \
    -ssl_cadir "/path/to/ca-certificates/" \
    -ssl_require 1
```

**Note:** CA directory must be properly hashed. Use `c_rehash` to create symbolic links:

```bash
c_rehash /path/to/ca-certificates/
```

## Client Certificates

Some brokers require client certificate authentication:

```tcl
mqtt::configure $client \
    -host "secure-broker.example.com" \
    -port 8883 \
    -ssl 1 \
    -ssl_cafile "/path/to/ca.crt" \
    -ssl_certfile "/path/to/client.crt" \
    -ssl_keyfile "/path/to/client.key" \
    -ssl_require 1
```

### With Password-Protected Key

If your private key is encrypted:

```tcl
mqtt::configure $client \
    -ssl 1 \
    -ssl_certfile "/path/to/client.crt" \
    -ssl_keyfile "/path/to/client.key" \
    -ssl_password "your_key_password" \
    -ssl_require 1
```

### Certificate File Formats

The TLS package accepts PEM-encoded certificates:

**Certificate (client.crt):**
```
-----BEGIN CERTIFICATE-----
MIIDXTCCAkWgAwIBAgIJAJC1...
...
-----END CERTIFICATE-----
```

**Private Key (client.key):**
```
-----BEGIN PRIVATE KEY-----
MIIEvgIBADANBgkqhkiG9w0B...
...
-----END PRIVATE KEY-----
```

## Server Name Indication (SNI)

SNI allows connecting to the correct virtual host:

```tcl
mqtt::configure $client \
    -host "192.168.1.100" \
    -ssl 1 \
    -ssl_servername "broker.example.com" \
    -ssl_require 1
```

This is useful when:
- Connecting via IP address but need hostname verification
- Multiple brokers share the same IP

## Self-Signed Certificates

For development with self-signed certificates:

### Option 1: Disable Verification (Development Only!)

```tcl
mqtt::configure $client \
    -ssl 1 \
    -ssl_require 0
```

### Option 2: Trust the Self-Signed Certificate

Better approach - add your self-signed cert as a trusted CA:

```tcl
mqtt::configure $client \
    -ssl 1 \
    -ssl_cafile "/path/to/self-signed.crt" \
    -ssl_require 1
```

### Generating Self-Signed Certificates

For testing purposes:

```bash
# Generate CA
openssl genrsa -out ca.key 2048
openssl req -new -x509 -days 365 -key ca.key -out ca.crt \
    -subj "/CN=Test CA"

# Generate server certificate
openssl genrsa -out server.key 2048
openssl req -new -key server.key -out server.csr \
    -subj "/CN=broker.example.com"
openssl x509 -req -days 365 -in server.csr -CA ca.crt -CAkey ca.key \
    -CAcreateserial -out server.crt

# Generate client certificate
openssl genrsa -out client.key 2048
openssl req -new -key client.key -out client.csr \
    -subj "/CN=client1"
openssl x509 -req -days 365 -in client.csr -CA ca.crt -CAkey ca.key \
    -CAcreateserial -out client.crt
```

## Complete SSL Example

```tcl
#!/usr/bin/env tclsh

lappend auto_path /path/to/mqtt-tcl
package require mqtt

proc on_connect {connack} {
    puts "Securely connected!"
    global client
    mqtt::subscribe $client "secure/topic" on_message -qos 1
}

proc on_message {topic message qos retain properties} {
    puts "Secure message: $message"
}

proc on_error {error} {
    puts "SSL Error: $error"
    exit 1
}

set client [mqtt::new]

mqtt::configure $client \
    -host "broker.example.com" \
    -port 8883 \
    -ssl 1 \
    -ssl_cafile "/etc/mqtt/ca.crt" \
    -ssl_certfile "/etc/mqtt/client.crt" \
    -ssl_keyfile "/etc/mqtt/client.key" \
    -ssl_require 1 \
    -username "secure_user" \
    -password "secure_pass" \
    -on_connect on_connect \
    -on_error on_error

puts "Connecting securely..."
mqtt::connect $client

vwait forever
```

## SSL Configuration Options Reference

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `-ssl` | Boolean | 0 | Enable SSL/TLS |
| `-ssl_cafile` | String | "" | Path to CA certificate file |
| `-ssl_cadir` | String | "" | Path to CA certificates directory |
| `-ssl_certfile` | String | "" | Path to client certificate |
| `-ssl_keyfile` | String | "" | Path to client private key |
| `-ssl_password` | String | "" | Password for encrypted private key |
| `-ssl_require` | Boolean | 1 | Require server certificate verification |
| `-ssl_servername` | String | "" | SNI hostname (defaults to -host) |

## Troubleshooting

### "certificate verify failed"

**Cause:** Server certificate cannot be verified against known CAs.

**Solutions:**
1. Ensure CA certificate is correct and accessible
2. Check certificate chain is complete
3. Verify certificate hasn't expired: `openssl x509 -in cert.crt -noout -dates`

### "handshake failed"

**Cause:** SSL/TLS negotiation failed.

**Solutions:**
1. Check port is correct (usually 8883 for MQTT over TLS)
2. Ensure client and server support common TLS versions
3. Verify certificate and key files match

### "unable to get local issuer certificate"

**Cause:** CA certificate chain incomplete.

**Solutions:**
1. Include intermediate certificates in CA file
2. Use full certificate chain file

### Debug SSL Connection

Enable verbose output:

```tcl
# Add before connecting
tls::init -ssl2 0 -ssl3 0 -tls1 1 -tls1.1 1 -tls1.2 1

# Check TLS version
proc on_connect {connack} {
    global client
    set sock [mqtt::cget $client socket]
    puts "TLS Status: [tls::status $sock]"
}
```

### Verify Certificate Manually

```bash
# Test connection
openssl s_client -connect broker.example.com:8883 -CAfile ca.crt

# View server certificate
openssl s_client -connect broker.example.com:8883 -showcerts
```

## Security Best Practices

1. **Always enable certificate verification** in production (`-ssl_require 1`)
2. **Keep private keys secure** with appropriate file permissions (600)
3. **Use strong passwords** for encrypted keys
4. **Rotate certificates** before expiration
5. **Use TLS 1.2 or higher** - older versions have known vulnerabilities
6. **Monitor certificate expiration** dates
7. **Store credentials securely** - don't hardcode passwords in scripts
