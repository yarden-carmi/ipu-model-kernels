{% macro adjust(reg, n) %}
{% for i in range(0, n | abs, 255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ [255, (n | abs) - i] | min }} ;;
{% endfor %}
{% endmacro %}
{% macro init_bias() %}
    SET LR7 LR9 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR0 ;;
    SET LR8 {{ cr.wend }} ; LD.MULT R0 LR8 {{ cr.weights }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endmacro %}
{% macro tap(dy, dx, index, interior) %}
{% if not interior and dy == -1 %}BEQ LR3 CR0 skip_{{index}}_{{interior}} ;;{% endif %}
{% if not interior and dy == 1 %}BGE.S LR3 {{ cr.ylast }} skip_{{index}}_{{interior}} ;;{% endif %}
{% if not interior and dx == -1 %}BEQ LR2 CR0 skip_{{index}}_{{interior}} ;;{% endif %}
{% if not interior and dx == 1 %}BGE.S LR2 {{ cr.xlast }} skip_{{index}}_{{interior}} ;;{% endif %}
{% if not interior %}    SET LR6 LR5 ; SET LR7 LR9 ;;{% endif %}
    {% set delta = dy * in0_d3 + dx %}
    {% if delta %}{{ 'INC' if delta > 0 else 'DEC' }} LR6 {{ delta | abs }} ; {% endif %}INC LR7 {{ 2 + index * 2 }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.weights }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L {% if interior %}; SET LR6 LR5 ; SET LR7 LR9{% endif %} ;;
skip_{{index}}_{{interior}}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
channel:
    SET LR2 CR0 ;;
column:
{% if padding %}
    SET LR10 CR0 ; BEQ LR2 CR0 column_edge ;;
    BGE.S LR2 {{ cr.xlast }} column_edge ;;
    SET LR10 CR1 ;;
column_edge:
{% endif %}
    SET LR3 CR0 ; SET LR5 LR2 ;;
    {{ init_bias() }}
row:
{% if padding %}
    BEQ LR3 CR0 edge ;;
    BGE.S LR3 {{ cr.ylast }} edge ;;
    BEQ LR10 CR0 edge ; SET LR6 LR5 ; SET LR7 LR9 ;;
    DEC LR6 {{ in0_d3 + 1 }} ; INC LR7 2 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% else %}
    SET LR6 LR5 ; SET LR7 LR9 ;;
    INC LR7 2 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% endif %}
{% for i in range(9) %}
    LD.MULT R0 LR7 {{ cr.weights }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L {% if not loop.last %}; INC LR7 1 ; INC LR6 {{ in0_d3 - 2 if i % 3 == 2 else 1 }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
{% if padding %}
    B taps_done ;;
edge:
{% for dy in range(-1, 2) %}{% for dx in range(-1, 2) %}{{ tap(dy, dx, (dy + 1) * 3 + dx + 1, false) }}{% endfor %}{% endfor %}
    SET LR8 LR3 ;;
taps_done:
{% endif %}
{% if out0_d2 <= 128 and padding == 1 %}
    INC LR3 1 ; ADD LR5 LR5 {{ cr.width }} ; BLT.S LR3 {{ cr.ylast }} row ;;
{% else %}
    INC LR3 1 ; ADD LR5 LR5 {{ cr.width }} ;;
    BEQ LR3 {{ cr.osize }}.L store_last ;;
    SET LR8 LR3 ;;
    INC.MODP2 LR8 CR0 7 ;;
    BNE LR8 CR0 row ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    {{ init_bias() }}
    B row ;;
store_last:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.osize }}.H column ;;
    INC LR9 20 ;;
    BLT.S LR9 {{ cr.wend }} channel ;;
    HALT ;;
