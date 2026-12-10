{% macro add(mask, last=false) %}
    LD.MULT R0 LR1 {{ cr.in0 }} {% if last %}; DEC LR9 1{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 {% if last %}; BNE LR9 CR0 outer{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 {{ cr.groups }} ;;
outer:
{% if (out0_d3 - 1) // 128 <= 32 %}
{% for b in range((out0_d3 - 1) // 128) %}
    {{ add(cr.full ~ '.L') }}
{% endfor %}
{% else %}
    SET LR8 {{ cr.blocks }} ;;
inner:
    {{ add(cr.full ~ '.L') }}
    DEC LR8 1 ;;
    BNE LR8 CR0 inner ;;
{% endif %}
    {{ add(cr.tail ~ '.L', true) }}
    HALT ;;
