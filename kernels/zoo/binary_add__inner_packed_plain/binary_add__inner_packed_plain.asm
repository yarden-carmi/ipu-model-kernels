{% set rowcount = (4 * out0_d3 + 127) // 128 %}
{% macro group(valid, mask) %}
{% for i in range(rowcount) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.last3 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.last3 }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR6 LR1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if i * 128 >= valid %}{{ cr.last2 }}.L{% elif (i + 1) * 128 >= valid %}{{ mask }}.L{% else %}{{ cr.last3 }}.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR1 1 ;;
{% endfor %}
{% endmacro %}
{% if out0_d2 % 4 == 0 and rowcount == 1 %}
{% macro fast(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.last0 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.last0 }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR6 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last0 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} fast_loop{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * ((out0_d2 + 3) // 4) > 1 %}
fast_loop:
    {{ fast(true) }}
{% endif %}
    {{ fast(false) }}
    HALT ;;
{% else %}
    SET LR5 {{ cr.channels }} ;;
channel:
    SET LR4 {{ cr.groups }} ;;
    BEQ LR4 CR0 last ;;
group:
    {{ group(4 * out0_d3, cr.last0) }}
    DEC LR4 1 ;;
    BNE LR4 CR0 group ;;
last:
    {{ group(((out0_d2 - 1) % 4 + 1) * out0_d3, cr.last1) }}
    DEC LR5 1 ;;
    BNE LR5 CR0 channel ;;
    HALT ;;
{% endif %}
