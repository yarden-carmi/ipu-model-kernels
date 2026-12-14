{% macro fast_row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0v }} ; BLT.S LR1 {{ cr.penultimate }} loop{% endif %} ;;
{% endmacro %}
{% if out0_d0 * out0_d1 == 1 %}
    LD.MULT R0 LR1 {{ cr.in0v }} ;;
{% if out0_d0 * out0_d1 * out0_d2 * (out0_d3 // 128) > 1 %}
loop:
    {{ fast_row(true) }}
{% endif %}
    {{ fast_row(false) }}
    HALT ;;
{% else %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.group_rows_p1 }} ;;
    SET LR6 {{ cr.groups }} ; LD.MULT R0 LR1 {{ cr.in0v }} ;;
inner:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ; DEC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR2 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0v }} ; BGT.S LR3 {{ cr.one1 }} inner ;;
    DEC LR6 1 ;;
    BEQ LR6 CR0 done ;;
    ADD LR1 LR1 {{ cr.skip0 }} ; SET LR3 {{ cr.group_rows_p1 }} ; LD.MULT R0 LR1 {{ cr.in0v }} ; B inner ;;
done:
    HALT ;;
{% endif %}
