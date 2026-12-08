{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR3 {% if i %}; INC LR3 1{% else %}; DEC LR5 1{% endif %} ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.in1 }} ; INC LR2 1 ;;
{% for col in range(2) %}
    MULT.EE {{ 'LR2' if col else 'LR0' }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} {{ 'LR2' if col else 'LR0' }} {% if col %}; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.recip }} ; INC LR6 128 ;;
    LD.MULT R1 LR2 {{ cr.recip }} ;;
    {# LR7 advances to the next input row; LR5 advances to the current output row. #}
{% macro product(src, next_row, branch=false) %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 {% if next_row %}; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; INC LR7 1{% endif %}{% if branch %} ; BLT.S LR5 {{ cr.last }} pairs{% endif %} ;;
{% endmacro %}
{% if out0_d0 * out0_d2 > 1 %}
pairs:
    {{ product('LR0', true) }}
    {{ product('LR6', true, true) }}
{% endif %}
    {{ product('LR0', true) }}
    {{ product('LR6', false) }}
    HALT ;;
