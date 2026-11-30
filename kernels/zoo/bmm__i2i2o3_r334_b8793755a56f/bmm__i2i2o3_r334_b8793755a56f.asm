{# The heads view is a flat reshape: block q = head*m + row (64 values) lies at flat 64*q, so 128-row q//2,
   lanes 64*(q%2). Both operands walk the blocks in flat order: row (LR1 or LR4) and window (LR2) step together.
   Pack: packed row P = in1 block P (in1 block = head*n + j), so packed[P] holds its 64 values at lanes 0-63.
   Compute: out[block q][n] = sum over k of A_q[k] * packed[head*n + n_idx][k]. #}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    SET LR2 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
pack_row:
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ cr.dotds }}.L {{ cr.qf_in1 }}.L {{ cr.packed }} LR6 ;;
    INC LR6 1 ; ADD LR2 LR2 {{ cr.k }} ;;
    BLT.S LR2 LR14 pack_next ;;
    DEC LR2 128 ; INC LR4 1 ;;
pack_next:
    BLT.S LR6 {{ cr.bn }} pack_row ;;
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.b }} ;;
    SET LR6 CR0 ; SET LR9 CR0 ; SET LR15 CR1 ;;
    INC LR15 1 ;;
compute_head:
    SET LR8 {{ cr.m }} ;;
compute_row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR10 LR6 ; SET LR11 {{ cr.n }} ;;
tile:
    SET LR12 LR11 ; SET LR13 CR0 ;;
    BLT.S LR11 LR14 tile_ready ;;
    SET LR12 LR14 ;;
tile_ready:
    LD.MULT R0 LR10 {{ cr.packed }} ; DEC LR13 1 ; BEQ LR12 CR1 last_dot ;;
{% macro dot() %}
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.dotds }}.L
{%- endmacro %}
dot_loop:
    {{ dot() }} ; INC LR10 1 ; INC LR13 1 ; DEC LR12 1 ; LD.MULT R0 LR10 {{ cr.packed }} ; BNE LR12 LR15 dot_loop ;;
last_dot:
    {{ dot() }} ; INC LR10 1 ; INC LR13 1 ; BLT.S LR14 LR11 full_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ; ADD LR2 LR2 {{ cr.k }} ;;
    BLT.S LR2 LR14 row_next ;;
    DEC LR2 128 ; INC LR1 1 ;;
row_next:
    DEC LR8 1 ;;
    BNE LR8 CR0 compute_row ;;
    ADD LR6 LR6 {{ cr.n }} ; DEC LR3 1 ;;
    BNE LR3 CR0 compute_head ;;
    HALT ;;
full_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ; DEC LR11 128 ; B tile ;;
