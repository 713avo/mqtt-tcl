# test_framework.tcl - Simple test framework for mqtt-tcl
#
# Usage:
#   source test_framework.tcl
#   test "test name" { ... test code ... }
#   run_tests

namespace eval ::testing {
    variable tests {}
    variable passed 0
    variable failed 0
    variable errors {}
    variable current_test ""

    # Register a test
    proc test {name body} {
        variable tests
        lappend tests [list $name $body]
    }

    # Assert that condition is true
    proc assert {condition {message ""}} {
        variable current_test
        if {![uplevel 1 [list expr $condition]]} {
            if {$message eq ""} {
                set message "Assertion failed: $condition"
            }
            error $message
        }
    }

    # Assert two values are equal
    proc assert_equal {expected actual {message ""}} {
        if {$expected ne $actual} {
            if {$message eq ""} {
                set message "Expected '$expected' but got '$actual'"
            }
            error $message
        }
    }

    # Assert two values are not equal
    proc assert_not_equal {expected actual {message ""}} {
        if {$expected eq $actual} {
            if {$message eq ""} {
                set message "Expected values to differ, but both are '$actual'"
            }
            error $message
        }
    }

    # Assert value is true (non-zero)
    proc assert_true {value {message ""}} {
        if {!$value} {
            if {$message eq ""} {
                set message "Expected true but got '$value'"
            }
            error $message
        }
    }

    # Assert value is false (zero)
    proc assert_false {value {message ""}} {
        if {$value} {
            if {$message eq ""} {
                set message "Expected false but got '$value'"
            }
            error $message
        }
    }

    # Assert that code throws an error
    proc assert_error {code {pattern ""}} {
        set caught 0
        if {[catch {uplevel 1 $code} err]} {
            set caught 1
            if {$pattern ne "" && ![string match $pattern $err]} {
                error "Expected error matching '$pattern' but got '$err'"
            }
        }
        if {!$caught} {
            error "Expected error but none was thrown"
        }
    }

    # Assert list contains element
    proc assert_contains {list element {message ""}} {
        if {$element ni $list} {
            if {$message eq ""} {
                set message "List does not contain '$element'"
            }
            error $message
        }
    }

    # Assert string matches pattern
    proc assert_match {pattern string {message ""}} {
        if {![string match $pattern $string]} {
            if {$message eq ""} {
                set message "String '$string' does not match pattern '$pattern'"
            }
            error $message
        }
    }

    # Assert numeric value is greater than
    proc assert_gt {value threshold {message ""}} {
        if {$value <= $threshold} {
            if {$message eq ""} {
                set message "Expected $value > $threshold"
            }
            error $message
        }
    }

    # Assert numeric value is less than
    proc assert_lt {value threshold {message ""}} {
        if {$value >= $threshold} {
            if {$message eq ""} {
                set message "Expected $value < $threshold"
            }
            error $message
        }
    }

    # Run all registered tests
    proc run_tests {} {
        variable tests
        variable passed
        variable failed
        variable errors
        variable current_test

        set passed 0
        set failed 0
        set errors {}

        puts "========================================"
        puts "Running [llength $tests] tests..."
        puts "========================================"
        puts ""

        foreach test_item $tests {
            lassign $test_item name body
            set current_test $name

            puts -nonewline "  $name ... "
            flush stdout

            if {[catch {uplevel #0 $body} err]} {
                incr failed
                lappend errors [list $name $err]
                puts "FAILED"
                puts "    Error: $err"
            } else {
                incr passed
                puts "OK"
            }
        }

        puts ""
        puts "========================================"
        puts "Results: $passed passed, $failed failed"
        puts "========================================"

        if {$failed > 0} {
            puts ""
            puts "Failed tests:"
            foreach err_item $errors {
                lassign $err_item name err
                puts "  - $name: $err"
            }
            return 0
        }

        return 1
    }

    # Reset test state
    proc reset {} {
        variable tests {}
        variable passed 0
        variable failed 0
        variable errors {}
    }

    # Export procedures
    namespace export test assert assert_equal assert_not_equal \
        assert_true assert_false assert_error assert_contains \
        assert_match assert_gt assert_lt run_tests reset
}

namespace import ::testing::*
