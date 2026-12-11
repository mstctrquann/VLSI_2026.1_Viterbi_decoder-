# Slide 05-06: clock that, clock uncertainty, rang buoc I/O, slew va load.
# Chu ky va IO lay tu profile spread/design.env; async reset van duoc STA.
# Viterbi parallel enable/done interface; time ns, capacitance pF.
# Time: ns. Capacitance: pF. Async rstn is kept timed, including recovery/removal (no blanket false path).
set all_in_ex_clk [remove_from_collection [all_inputs] [get_ports $CLOCK_PORT]]
set all_out [all_outputs]
create_clock -name clk -period $CLOCK_PERIOD [get_ports $CLOCK_PORT]
set_clock_uncertainty $CLOCK_UNCERTAINTY [get_clocks clk]
set_input_delay -max $IO_DELAY_MAX -clock [get_clocks clk] $all_in_ex_clk
set_input_delay -min $IO_DELAY_MIN -clock [get_clocks clk] $all_in_ex_clk
set_output_delay -max $IO_DELAY_MAX -clock [get_clocks clk] $all_out
set_output_delay -min $IO_DELAY_MIN -clock [get_clocks clk] $all_out
set_driving_cell -lib_cell BUFX2 -pin Y $all_in_ex_clk
set_load $OUTPUT_LOAD $all_out
