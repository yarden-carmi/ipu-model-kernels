{# Scalar-position reference path: weights occupy the output lanes. #}
{% macro addimm(reg, value) %}
{% for i in range(value // 255) %}
    INC {{ reg }} 255 ;;
{% endfor %}
{% if value % 255 %}
    INC {{ reg }} {{ value % 255 }} ;;
{% endif %}
{% endmacro %}
{% macro product(last=false) %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1{% if not last %} ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR10 CR0 ; SET LR13 CR0 ;;
    {{ addimm('LR10', out0_d0) }}
    DEC LR6 1 ;;
    INC LR13 128 ;;
batch:
    SET LR11 CR0 ;;
    {{ addimm('LR11', out0_d1) }}
position:
    SET LR5 CR0 ; SET LR12 {{ cr.tiles }} ;;
tile:
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; SET LR3 LR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    SET LR7 CR0 ; SET LR4 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
lane:
    {{ product() }}{{ product() }}{{ product(true) }}
    INC LR7 1 ; INC LR4 1 ; BLT.S LR7 {{ cr.lastk }} more ;;
    B finished_k ;;
more:
    BLT.S LR4 LR13 same_row ;;
    SET LR4 CR0 ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
same_row:
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; B lane ;;
finished_k:
    INC LR6 1 ; DEC LR12 1 ; BEQ LR12 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR1 {{ (in0_d2 + 127) // 128 }} ; DEC LR11 1 ; BEQ LR11 CR1 batch_done ;;
    B position ;;
batch_done:
    SET LR2 CR0 ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
{% for c in range(in1_d1) %}
{% for rep in range(out1_d1 // in1_d1) %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    {{ addimm('LR4', c) }}{{ addimm('LR5', (c * (out1_d1 // in1_d1) + rep) * out1_d2) }}{{ addimm('LR7', in1_d2) }}
copy_{{ c }}_{{ rep }}:
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.out1_tail }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR5 ; INC LR4 {{ in1_d1 }} ; DEC LR7 1 ;;
    INC LR5 1 ; BNE LR7 CR0 copy_{{ c }}_{{ rep }} ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
    INC LR3 {{ (c * in1_d3) // 128 }} ; INC LR4 {{ (c * in1_d3) % 128 }} ; LD.MULT.CYCLIC LR3 {{ cr.out0 }} LR0 ;;
    MULT.RC.VE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.out1_tail }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR5 ;;
{% endfor %}
{% endfor %}
    HALT ;;
