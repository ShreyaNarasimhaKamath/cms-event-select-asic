# Shared environment for the Yosys + OpenROAD flow. Source this file.
# TOOLS : directory containing yosys / openroad / magic (default: first of $ASIC_ENV/bin or PATH)
# PDK_ROOT must contain sky130A/ (open_pdks build).
: "${ASIC_ENV:=}"
[ -n "$ASIC_ENV" ] && export PATH="$ASIC_ENV/bin:$PATH"
: "${PDK_ROOT:?set PDK_ROOT to the folder that contains sky130A}"
export PDK_ROOT
export SC="$PDK_ROOT/sky130A/libs.ref/sky130_fd_sc_hd"
export LIB_TT="$SC/lib/sky130_fd_sc_hd__tt_025C_1v80.lib"
export TECH_LEF="$SC/techlef/sky130_fd_sc_hd__nom.tlef"
export CELL_LEF="$SC/lef/sky130_fd_sc_hd.lef"
