create_clock -name ram_clk -period $clock_period [get_ports clk]
set_input_delay 2.0 -clock ram_clk [get_ports {en we* addr* wdata*}]
set_output_delay 2.0 -clock ram_clk [get_ports {rdata*}]
