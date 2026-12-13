{# Scalar-position reference path: weights occupy the output lanes. #}
{% macro product(last=false) %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1{% if not last %} ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR10 {{ cr.batchcount }} ; SET LR13 CR0 ;;
    DEC LR6 1 ;;
    INC LR13 128 ;;
batch:
    SET LR11 {{ cr.positions }} ;;
position:
    SET LR5 CR0 ; SET LR12 {{ cr.tiles }} ;;
tile:
    SET LR8 LR1 ; SET LR9 LR2 ;;
    INC LR8 {{ in0_d1 // 128 }} ; INC LR9 {{ in0_d1 % 128 }} ;;
    BLT.S LR9 LR13 odd_ready ;;
    SUB LR9 LR9 LR13 ; INC LR8 1 ;;
odd_ready:
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; SET LR3 LR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% if k // 2 > 0 %}
    SET LR7 CR0 ;;
pair:
    SET LR4 LR2 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    {{ product() }}{{ product() }}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    SET LR4 LR9 ; ADD LR8 LR8 {{ cr.groups }} ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    {{ product() }}{{ product() }}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; ADD LR3 LR3 {{ cr.groups }} ; INC LR7 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    BLT.S LR7 {{ cr.pairs }} pair ;;
{% endif %}
{% if k % 2 %}
    SET LR4 LR2 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    {{ product() }}{{ product() }}{{ product(true) }}
{% endif %}
    INC LR6 1 ; DEC LR12 1 ; BEQ LR12 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR2 1 ; DEC LR11 1 ; BEQ LR11 CR1 batch_done ;;
    BLT.S LR2 LR13 position ;;
    SET LR2 CR0 ; INC LR1 1 ; B position ;;
batch_done:
    ADD LR1 LR1 {{ cr.batchstep }} ; SET LR2 CR0 ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
    HALT ;;
