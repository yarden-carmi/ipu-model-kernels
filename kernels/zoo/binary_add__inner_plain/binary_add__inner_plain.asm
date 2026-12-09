{% macro add_row(ds, prefetch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} loop{% endif %} ;;
{% endmacro %}
{% if out0_d2 % 128 == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) > 1 %}
loop:
    {{ add_row('CR15.L', true) }}
{% endif %}
    {{ add_row('CR15.L') }}
{% else %}
    SET LR1 CR0 ; SET LR2 CR0 ;;
row:
    SET LR3 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR3 1 ;;
    BEQ LR3 {{ cr.width }} last_chunk ;;
    {{ add_row('CR15.L') }}
    INC LR1 1 ; B chunk ;;
last_chunk:
    {{ add_row(cr.tail ~ '.L') }}
    INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.rows }} row ;;
{% endif %}
    HALT ;;
