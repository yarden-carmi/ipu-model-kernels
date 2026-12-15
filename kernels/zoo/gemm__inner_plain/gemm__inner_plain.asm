    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR10 {{ cr.batchcount }} ; DEC LR6 1 ; SET LR15 CR0 ;;
    INC LR15 {% if k % 128 == 0 %}127{% else %}128{% endif %} ;;
batch:
    SET LR9 {{ cr.positions }} ; SET LR11 CR0 ;;
    SET LR12 {{ cr.batchcount }} ;;
    SUB LR12 LR12 LR10 ;;
position:
    SET LR5 CR0 ; SET LR14 {{ cr.tiles }} ;;
tile:
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; SET LR3 LR1 ;;
    SET LR4 CR0 ; SET LR7 {{ cr.lastk }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    INC LR7 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
{% macro tap() %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
{% endmacro %}
dot:
{% if k % 128 == 0 %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR7 1 ; BLT.S LR4 LR15 dot ;;
    BEQ LR7 CR0 dot_done ;;
    SET LR4 CR0 ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; B dot ;;
{% else %}
    {{ tap() }}
    INC LR4 1 ; DEC LR7 1 ; BEQ LR7 CR1 dot_done ;;
    BLT.S LR4 LR15 dot ;;
    DEC LR4 128 ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; B dot ;;
{% endif %}
dot_done:
    INC LR6 1 ; DEC LR14 1 ; BEQ LR14 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    ADD LR1 LR1 {{ cr.groups }} ; DEC LR9 1 ;;
    BNE LR9 CR0 position ;;
    DEC LR10 1 ; BNE LR10 CR1 batch ;;
    SET LR6 CR0 ; SET LR0 CR0 ; SET LR10 CR0 ;;
    INC LR10 {{ out1_d3 }} ; DEC LR6 1 ;;
{% for c in range(out1_d1) %}
    SET LR5 CR0 ; SET LR7 CR0 ;;
    INC LR5 {{ (c // 2) * out1_d3 }} ;;
transpose_col_{{ c }}:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR2 CR0 ;;
    INC LR8 {{ (out0_d2 - 1) // 128 }} ; SET LR3 CR0 ;;
    LD.MULT R0 LR8 {{ cr.out0 }} ;;
transpose_row_{{ c }}:
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD2 LRD2 7 ; INC LR8 {{ (out0_d2 + 127) // 128 }} ; INC LR9 1 ; LD.MULT R0 LR8 {{ cr.out0 }} ;;
    ADDBI LRD2 1 ; BLT.S LR9 {{ cr.positions }} transpose_row_{{ c }} ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR6 ; INC LR6 1 ; INC LR5 1 ; INC LR7 1 ;;
    BLT.S LR7 LR10 transpose_col_{{ c }} ;;
{% endfor %}
    HALT ;;
