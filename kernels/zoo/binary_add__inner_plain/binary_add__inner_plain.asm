{% macro row(mask, branch=false) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MASK LR2 {{ cr.masks }} ; ADD LR3 LR2 CR0 ;;
    MULT.VE LR0 CR1 7 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; INC LR2 1 ;;
    MULT.VE LR1 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 {% if branch %}; BLT.S LR3 {{ cr.last_row }} outer{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ;;
outer:
{% if in0_d2 <= 128 or in0_d2 % 128 == 0 %}
    {{ row(cr.tail ~ '.L', true) }}
{% else %}
{% if in0_d2 > 128 %}
    SET LR4 {{ cr.chunks }} ;;
    DEC LR4 1 ;;
inner:
    {{ row('CR15.L') }}
    DEC LR4 1 ;;
    BGT.S LR4 CR0 inner ;;
{% endif %}
    {{ row(cr.tail ~ '.L') }}
    BLT.S LR3 {{ cr.last_row }} outer ;;
{% endif %}
    HALT ;;
