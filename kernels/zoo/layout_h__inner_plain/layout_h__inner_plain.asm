# Input is one dense [C,W,H] stream. Store each H run separately
# (physical order N,C,W), so no output row mixes channels.
# LRD0/LRD2: source/dest lane lists, with four active bytes each.
# LR4/LR5: source/dest row, LR6: groups left in row, LR7: full rows
# left before final row of the H run. LR9 is 1 when R0 needs a load.
{% macro move() %}
MULT.VE LR8 CR1 0 LR8 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 4
{% endmacro %}
{% macro store(ds) %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5
{% endmacro %}
    SET LR8 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR1 {{ cr.lane_bytes }} ; SET LR7 {{ cr.full_rows }} ; SET LR9 CR1 ;;
row:
    SET LR3 {{ cr.lane_bytes }} ; SET LR6 {{ cr.full_groups }} ; BNE LR7 CR0 begin ;;
    SET LR6 {{ cr.tail_groups }} ;;
begin:
    BEQ LR9 CR0 chunk ;;
load:
    SET LR9 CR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
chunk:
    {{ move() }} ; DEC LR6 1 ; BEQ LR1 {{ cr.last_source }} source_end ;;
    ADDBI LRD0 4 ; ADDBI LRD2 4 ; BNE LR6 CR0 chunk ;;
    BEQ CR0 CR0 write ;;
source_end:
    SET LR1 {{ cr.lane_bytes }} ; INC LR4 1 ; SET LR9 CR1 ; BEQ LR6 CR0 write ;;
    ADDBI LRD2 4 ; BEQ CR0 CR0 load ;;
write:
    BEQ LR7 CR0 tail ;;
    {{ store(cr.full) }} ; DEC LR7 1 ; BEQ CR0 CR0 next ;;
tail:
    {{ store(cr.tail) }} ; SET LR7 {{ cr.full_rows }} ;;
next:
    INC LR5 1 ;;
    BNE LR5 {{ cr.output_rows }} row ;;
    HALT ;;
