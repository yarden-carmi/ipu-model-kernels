{% macro add_row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR2 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 LR11 loop{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) > 1 %}
loop:
    {{ add_row(true) }}
{% endif %}
    {{ add_row(false) }}
{% if out0_d0 * ((out0_d1 + 1499) // 1500) * ((1500 * out0_d2 + 127) // 128) > out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) %}
    SET LR3 {{ cr.pad_rows }} ;;
pad:
    SET LR2 LR1 ; INC LR1 1 ; DEC LR3 1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BGT.S LR3 CR1 pad ;;
{% endif %}
    HALT ;;
