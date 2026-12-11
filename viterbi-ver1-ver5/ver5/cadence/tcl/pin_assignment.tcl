# Slide 14: rai chan input/output theo huong. Spread dung met3.
# Use directions, not counter-specific port names.
set input_ports [get_db [get_db ports -if {.direction == in}] .name]
set output_ports [get_db [get_db ports -if {.direction == out}] .name]
set left_pins $input_ports
if {[llength $left_pins] > 0} {
    edit_pin -fix_overlap 1 -side left -layer met3 -spread_type side -pin $left_pins
}
if {[llength $output_ports] > 0} {
    edit_pin -fix_overlap 1 -side right -layer met3 -spread_type side -pin $output_ports
}
