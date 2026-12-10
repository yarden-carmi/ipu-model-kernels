{% macro load() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR10 {{cr.rows}} ;;
row:
    # Initialize before pre-incrementing: LR operations in a word read in parallel.
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR9 {{cr.chunks}} ;;
    {{load()}} ; DEC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; DEC LR9 1 ;;
    SET LR3 CR0 ; SET LR7 LR14 ; BNE LR9 CR0 single_lane ;;
    SET LR7 {{cr.end}} ;;
single_lane:
    # MULT sees the incremented lane; branches see the cycle-start lane.
    DEC LR3 1 ;;
    {{load()}} ; DEC LR7 1 ; BEQ LR7 CR0 single_last ;;
    DEC LR7 1 ;;
loop_single:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR3 1 ; {{load()}} ; BLT.S LR3 LR7 loop_single ;;
single_last:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR3 1 ; BNE LR9 CR0 chunk ;;
    LD.MULT.CYCLIC LR5 {{cr.in1}} LR0 ; DEC LR6 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; BEQ LR6 CR0 last_tile ;;
    # AAQ sees the forwarded address, so advance it after the store.
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; DEC LR10 1 ;;
    INC LR5 1 ; ADD LR8 LR8 {{cr.chunks}} ; BNE LR10 CR0 row ;;
    HALT ;;
