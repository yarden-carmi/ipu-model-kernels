{% macro add(ds, tag) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR5 LR1 ; BLT.S LR1 {{ cr.lastin }} load_next_{{ tag }} ;;
    BEQ LR0 CR0 load_first_{{ tag }} ;;
load_next_{{ tag }}:
    INC LR5 1 ;;
load_first_{{ tag }}:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR6 ;;
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}
    INC LR6 128 ;;
outer:
    SET LR4 {{ cr.blocks }} ;;
    DEC LR4 1 ;;
    BEQ LR4 CR0 last ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
full:
    INC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR6 ;;
    LD.MULT R0 LR3 {{ cr.in1 }} ; MULT.RC.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR3 1 ; DEC LR4 1 ; BNE LR4 CR1 full ;;
last:
    {{ add(cr.tail ~ '.L', 'last') }}
    ADD LR2 LR2 {{ cr.lastlen }} ;;
    BLT.S LR2 {{ cr.width }} no_carry ;;
    SUB LR2 LR2 {{ cr.width }} ; INC LR1 1 ;;
no_carry:
    BLT.S LR3 {{ cr.rows }} outer ;;
    HALT ;;
