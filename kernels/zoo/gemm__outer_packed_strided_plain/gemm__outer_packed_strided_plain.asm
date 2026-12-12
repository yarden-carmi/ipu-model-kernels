    SET LR0 CR0 ; SET LR6 CR0 ; SET LR10 {{ cr.batchcount }} ;;
    DEC LR6 1 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
batch:
    SET LR1 CR0 ; SET LR9 {{ cr.positions }} ; SET LR11 CR0 ;;
    SET LR12 {{ cr.batchcount }} ;;
    SUB LR12 LR12 LR10 ;;
position:
    SET LR5 CR0 ; SET LR14 {{ cr.tiles }} ;;
tile:
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; SET LR3 LR1 ;;
    SET LR4 LR12 ; SET LR7 {{ cr.lastk }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    INC LR7 1 ;;
{% set block = [32, 64 // (in0_d1 // k)] | min %}
{% macro tap(last) %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; INC LR4 {{ (in0_d1 // k) * in0_d0 }}{% if not last %} ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0{% endif %} ;;
{% endmacro %}
dot:
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
{% for i in range(block) %}
    {{ tap(loop.last) }}
{% endfor %}
    BLT.S LR4 LR15 nowrap ;;
    SUB LR4 LR4 LR15 ; INC LR3 1 ;;
nowrap:
    DEC LR7 {{ block }} ;;
    BEQ LR7 CR0 dot_done ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; B dot ;;
dot_done:
    INC LR6 1 ; DEC LR14 1 ; BEQ LR14 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR11 1 ; ADD LR1 LR1 {{ cr.groups }} ; DEC LR9 1 ;;
    BLT.S LR11 {{ cr.lastk }} position ;;
    BEQ LR11 {{ cr.lastk }} position ;;
    SET LR11 CR0 ; SET LR1 CR0 ; INC LR12 {{ in0_d0 }} ;;
    BNE LR9 CR0 position ;;
    DEC LR10 1 ; BNE LR10 CR1 batch ;;
    HALT ;;
