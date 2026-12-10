{% macro adjust(reg, n) %}
{% for i in range(0, n | abs, 255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ [255, (n | abs) - i] | min }} ;;
{% endfor %}
{% endmacro %}
{% macro tap(dy, dx, index) %}
{% if dy == -1 %}BEQ LR3 CR0 skip_{{index}} {% if dx == 0 %}; SET LR6 LR5 ; SET LR7 LR9{% endif %} ;;{% endif %}
{% if dy == 1 %}BGE.S LR3 {{ cr.ylast }} skip_{{index}} {% if dx == 0 %}; SET LR6 LR5 ; SET LR7 LR9{% endif %} ;;{% endif %}
{% if dx == -1 %}BEQ LR2 CR0 skip_{{index}} ; SET LR6 LR5 ; SET LR7 LR9 ;;{% endif %}
{% if dx == 1 %}BGE.S LR2 {{ cr.xlast }} skip_{{index}} ; SET LR6 LR5 ; SET LR7 LR9 ;;{% endif %}
{% if dy == 0 and dx == 0 %}SET LR6 LR5 ; SET LR7 LR9 ;;{% endif %}
    {% set delta = dy * in0_d3 + dx %}
    {% if delta %}{{ 'INC' if delta > 0 else 'DEC' }} LR6 {{ delta | abs }} ; {% endif %}INC LR7 {{ 2 + index * 2 }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.weights }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ;;
skip_{{index}}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
channel:
    SET LR2 CR0 ;;
column:
    SET LR3 CR0 ; SET LR5 LR2 ;;
row:
    LD.MULT R0 LR9 {{ cr.weights }} ; SET LR7 LR9 ;;
    INC LR7 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; LD.MULT R0 LR7 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ;;
{% for dy in range(-1, 2) %}{% for dx in range(-1, 2) %}{{ tap(dy, dx, (dy + 1) * 3 + dx + 1) }}{% endfor %}{% endfor %}
    INC LR3 1 ; ADD LR5 LR5 {{ cr.width }} ;;
    BEQ LR3 {{ cr.height }} store_last ;;
    SET LR8 LR3 ;;
    INC.MODP2 LR8 CR0 7 ;;
    BNE LR8 CR0 row ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B row ;;
store_last:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.width }} column ;;
    INC LR9 20 ;;
    BLT.S LR9 {{ cr.wend }} channel ;;
    HALT ;;
