# Out-Of-Context Synthesis: No mapping to external package pins, thus bypassing slow IO buffers and getting 
#   a realistic timing estimation for when we setup the AXI DMA to DDR connection

# create_clock -period 3.600 -name sys_clk [get_ports clk]

create_clock -period 4.700 -name clk_core [get_ports clk_core]

create_clock -period 4.800 -name clk_cache [get_ports clk_cache]

set_clock_groups -asynchronous \
    -group [get_clocks clk_core] \
    -group [get_clocks clk_cache]
