{% macro pixel(label, upper) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR6 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; DEC LR6 1 ; INC LR7 127 ;;
    INC LR1 1 ;;
{% if upper %}
    INC LR6 {{ out0_d1 }} ;;
{% endif %}
{{ label }}:
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; INC LR6 1 ; INC LR7 1 ;;
    MULT.EE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR5 1 ; BLT.S LR5 {{ cr.width }} {{ label }} ;;
{% endmacro %}
    SET LR3 {{ cr.planes }} ;;
plane:
    SET LR4 {{ cr.pairs }} ;;
{% if out0_d3 // 2 > 0 %}
pair:
    {{ pixel('first_lane', false) }}
    {{ pixel('second_lane', true) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; DEC LR4 1 ;;
    BNE LR4 CR0 pair ;;
{% endif %}
{% if out0_d3 % 2 %}
    {{ pixel('last_lane', false) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.half }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endif %}
    DEC LR3 1 ;;
    BNE LR3 CR0 plane ;;
    HALT ;;
