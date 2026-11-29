{% macro loadcoef() %}LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1{% endmacro %}
{% macro step(last) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ loadcoef() }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if not last %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.chunks }}{% endif %} ;;
{% if not last %}    {{ loadcoef() }} ;;
{% endif %}{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    SET LR9 {{ cr.n }} ; DEC LR3 1 ; DEC LR5 1 ;;
channel:
    SET LR6 CR0 ; SET LR11 {{ cr.height }} ;;
row:
    SET LR7 {{ cr.chunks }} ;;
tile:
    SET LR8 LR5 ; SUB LR2 LR6 {{ cr.chunks }} ; SET LR4 {{ cr.k }} ;;
    {{ loadcoef() }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ loadcoef() }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.chunks }} ;;
    {{ loadcoef() }} ;;
{% if k <= 32 %}
{% for i in range(k) %}{{ step(loop.last) }}{% endfor %}
{% else %}
reduce:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ loadcoef() }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR4 1 ;;
    BEQ LR4 CR0 finish ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.chunks }} ;;
    {{ loadcoef() }} ; B reduce ;;
finish:
{% endif %}
    BNE LR7 CR1 full_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; B stored ;;
full_tile:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
stored:
    INC LR6 1 ; DEC LR7 1 ;;
    BNE LR7 CR0 tile ;;
    ADD LR6 LR6 {{ cr.skip }} ; DEC LR11 1 ;;
    BNE LR11 CR0 row ;;
    SET LR5 LR8 ; DEC LR9 1 ;;
    BNE LR9 CR0 channel ;;
    HALT ;;
