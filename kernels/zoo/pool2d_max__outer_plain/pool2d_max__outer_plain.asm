{% macro reduce(op) %}MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX{{ op }}{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR7 CR0 ;;
fast_y:
    SET LR4 CR0 ; SET LR5 LR1 ; ADD LR6 LR1 {{ cr.in0_d3 }} ;;
    DEC LR5 1 ; DEC LR6 1 ;;
fast_x:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR5 1 ;;
    {{ reduce('.FIRST') }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR5 1 ;;
    {{ reduce('') }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR6 1 ;;
    {{ reduce('') }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR6 1 ;;
    {{ reduce('') }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR4 1 ;;
    INC LR2 1 ;;
    BLT.S LR4 {{ cr.out0_d3 }} fast_x ;;
    ADD LR1 LR1 {{ cr.vertical_step }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.out0_d2 }} fast_y ;;
    INC LR0 1 ;;
    BLT.S LR0 {{ cr.out0_d0 }} fast_batch ;;
    HALT ;;
fast_batch:
    SET LR3 CR0 ; ADD LR7 LR7 LR15 ; SET LR1 LR7 ; B fast_y ;;
