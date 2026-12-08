{# Each output row consumes one distinct bias row and one distinct input row;
   neither load can be reused across output rows. #}
{% macro bias_load() %}
LD.MULT R0 LR1 {{ cr.bias }}
{% endmacro %}
{% macro subtract_row() %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_bias }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR2 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{% endmacro %}
    {{ bias_load() }} ; DEC LR2 1 ;;
{% set n = out0_d0 * ((out0_d1 + 127) // 128) %}
{% if n <= 32 %}
{% for row in range(n) %}
    {{ subtract_row() }} {% if row + 1 == n %}; HALT{% else %}; INC LR1 1 ; {{ bias_load() }}{% endif %} ;;
{% endfor %}
{% else %}
row_loop:
    {{ subtract_row() }} ; INC LR1 1 ; BEQ LR1 {{ cr.rows }} done ;;
    {{ bias_load() }} ; B row_loop ;;
done:
    HALT ;;
{% endif %}
