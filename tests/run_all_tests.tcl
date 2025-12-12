#!/usr/bin/env tclsh
# run_all_tests.tcl - Run all mqtt-tcl tests
#
# Usage:
#   tclsh run_all_tests.tcl [options]
#
# Options:
#   --unit-only     Run only unit tests (no network required)
#   --integration   Run integration tests (requires network)
#   --all           Run all tests (default)

set script_dir [file dirname [file normalize [info script]]]

# Parse arguments
set run_unit 1
set run_integration 1

foreach arg $argv {
    switch -exact $arg {
        "--unit-only" {
            set run_integration 0
        }
        "--integration" {
            set run_unit 0
        }
        "--all" {
            set run_unit 1
            set run_integration 1
        }
        "--help" {
            puts "Usage: tclsh run_all_tests.tcl \[options\]"
            puts ""
            puts "Options:"
            puts "  --unit-only     Run only unit tests (no network required)"
            puts "  --integration   Run integration tests (requires network)"
            puts "  --all           Run all tests (default)"
            exit 0
        }
    }
}

puts "=============================================="
puts "    mqtt-tcl Test Suite"
puts "=============================================="
puts ""

set total_passed 0
set total_failed 0
set test_files {}

if {$run_unit} {
    lappend test_files "test_protocol.tcl"
    lappend test_files "test_api.tcl"
}

if {$run_integration} {
    lappend test_files "test_integration.tcl"
}

foreach test_file $test_files {
    set test_path [file join $script_dir $test_file]

    if {![file exists $test_path]} {
        puts "WARNING: Test file not found: $test_file"
        continue
    }

    puts ""
    puts "----------------------------------------------"
    puts "Running: $test_file"
    puts "----------------------------------------------"
    puts ""

    # Run test in subprocess to isolate failures
    if {[catch {
        set result [exec tclsh $test_path 2>@1]
        puts $result

        # Parse results from output
        if {[regexp {Results: (\d+) passed, (\d+) failed} $result -> passed failed]} {
            incr total_passed $passed
            incr total_failed $failed
        }
    } err]} {
        puts "Test file failed: $err"
        incr total_failed
    }
}

puts ""
puts "=============================================="
puts "    Final Results"
puts "=============================================="
puts ""
puts "Total Passed: $total_passed"
puts "Total Failed: $total_failed"
puts ""

if {$total_failed > 0} {
    puts "SOME TESTS FAILED"
    exit 1
} else {
    puts "ALL TESTS PASSED"
    exit 0
}
