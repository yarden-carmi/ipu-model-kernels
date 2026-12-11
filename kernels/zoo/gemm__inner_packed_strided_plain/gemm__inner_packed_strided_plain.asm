{% macro planes(scalar, first=false) %}
{% for p in range(2) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first and p == 0 %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ; SET LR15 {{ cr.rows }} ; DEC LR5 1 ;;
    DEC LR8 1 ;;
    SET LR12 CR0 ;;
    DEC LR12 1 ;;
row:
{% for i in range((in1_d2 + 127) // 128) %}
    LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR0 ; INC LR12 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endfor %}
    SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    {{ planes('CR1', true) }}
    SET LR10 {{ cr.k }} ; SET LR11 LR6 ; SET LR3 LR8 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
{% set width = in0_d3 * (2 if in0_d3 <= 64 and in0_d2 % 2 == 0 and k % (2 * in0_d3) == 0 else 1) %}
{% if k % width == 0 %}
segment:
    SET LR1 CR0 ;;
    INC LR1 {{ width }} ;;
dot:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR1 1 ; BNE LR1 CR1 dot ;;
    DEC LR10 {{ width }} ; INC LR11 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
    BEQ LR10 CR0 finished_dot ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; B segment ;;
finished_dot:
{% else %}
dot:
    {{ planes('LR3') }}
    DEC LR10 1 ; INC LR3 1 ;;
    BNE LR3 {{ cr.in0_d3 }} same_row ;;
    SET LR3 CR0 ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
same_row:
    BNE LR10 CR0 dot ;;
{% endif %}
    DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR8 LR3 ; SET LR6 LR11 ;;
    DEC LR15 1 ; BNE LR15 CR1 row ;;
    HALT ;;
