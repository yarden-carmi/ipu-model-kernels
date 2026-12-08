{% macro affine(next) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {% if next %}INC LR12 1{% endif %} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {% if next %}ADD LR10 LR10 {{ cr.blocks }} ; LD.MULT R0 LR10 {{ cr.in0 }}{% endif %} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; ADD LR11 LR11 {{ cr.out_step }} {% if next %}; BLT.S LR12 LR14 pixel{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR6 CR0 ;;
    INC LR2 128 ; INC LR3 128 ; SET LR14 {{ cr.width }} ;;
    INC LR3 128 ; SET LR15 {{ cr.in0_d0 }} ;;
    INC LR3 128 ;;
    DEC LR14 1 ; DEC LR15 1 ;;
chunk:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR10 LR6 ; SET LR13 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ; SET LR9 LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c3 }} LR3 ;;
batch:
    SUB LR11 LR9 {{ cr.out_step }} ; SET LR12 CR0 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ; BEQ LR14 CR0 last ;;
pixel:
    {{ affine(true) }}
last:
    {{ affine(false) }}
    ADD LR10 LR10 {{ cr.blocks }} ;;
    ADD LR9 LR9 {{ cr.blocks }} ; INC LR13 1 ; BLT.S LR13 LR15 batch ;;
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.blocks }} chunk ;;
    HALT ;;
