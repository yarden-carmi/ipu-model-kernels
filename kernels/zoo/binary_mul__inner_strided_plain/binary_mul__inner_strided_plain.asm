{% macro mul(idx, reg, acc) %}MULT.RC.VV {{ idx }} {{ reg }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; {{ acc }}{% endmacro %}
{% macro bias() %}MULT.RC.VE LR3 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L{% endmacro %}
{% macro store(ptr) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ ptr }}{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    ADD LR2 LR1 LR1 ; SET LR7 CR0 ;;
    ADD LR3 LR2 LR1 ;;
    BLT.S CR1 {{ cr.pack }} narrow ;;
chunk:
    LD.MULT.CYCLIC LR4 {{ cr.c0 }} LR1 ; SET LR5 LR4 ;;
    LD.MULT.CYCLIC LR4 {{ cr.c2 }} LR2 ; SET LR6 LR4 ;;
    LD.MULT.CYCLIC LR4 {{ cr.c1 }} LR3 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ; SUB LR6 LR6 {{ cr.blocks }} ;;
wide_row:
    {{ mul('LR1', 'R0', 'ACC.ADD.FIRST') }} ; ADD LR5 LR5 {{ cr.blocks }} ; ADD LR6 LR6 {{ cr.blocks }} ;;
    {{ mul('LR2', 'R0', 'ACC.ADD') }} ; BLT.S LR5 {{ cr.end_rows }} wide_next ;;
    {{ bias() }} ; ACC.ADD ; {{ store('LR6') }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.blocks }} chunk ;;
    HALT ;;
wide_next:
    {{ bias() }} ; ACC.ADD ; {{ store('LR6') }} ; LD.MULT R0 LR5 {{ cr.in0 }} ; BEQ CR0 CR0 wide_row ;;
narrow:
    LD.MULT.CYCLIC LR0 {{ cr.c1 }} LR3 ; SET LR5 CR0 ; DEC LR7 1 ;;
packed_row:
    {{ bias() }} ; ACC.ADD.FIRST ; SET LR4 CR0 ; SET LR6 LR1 ; INC LR7 1 ;;
packed_slot:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR1 ;;
    LD.MULT R0 LR4 {{ cr.c0 }} ; INC LR5 1 ;;
    {{ mul('LR6', 'R0', 'ACC.ADD') }} ; LD.MULT R1 LR4 {{ cr.c2 }} ;;
    {{ mul('LR6', 'R1', 'ACC.ADD') }} ; INC LR4 1 ;;
    SUB LR6 LR6 {{ cr.width }} ; BLT.S LR4 {{ cr.pack }} packed_slot ;;
    {{ store('LR7') }} ; BLT.S LR5 {{ cr.end_rows }} packed_row ;;
    HALT ;;
