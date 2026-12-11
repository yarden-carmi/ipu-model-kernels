{% macro group(odd=false, looping=false) %}
{% set valid = in0_d2 if odd else 2 * in0_d2 %}
{% for i in range((valid + 127) // 128) %}
{% if broadcast == 'col' %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1 ;;
    MULT.RC.VE LR14 LR14 0 LR14 {{ cr.sixtyfour }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.odd_ds if odd else cr.lastds) if loop.last else cr.sixtyfour }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% else %}
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.sixtyfour }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.odd_ds if odd else cr.lastds) if loop.last else cr.sixtyfour }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if looping and loop.last %}; INC LR3 1 ; BLT.S LR3 {{ cr.group_count }} row{% endif %} ;;
{% endif %}
{% endfor %}
{% if odd and (in0_d2 + 127) // 128 < (2 * in0_d2 + 127) // 128 %}
    INC LR0 {{ (2 * in0_d2 + 127) // 128 - (in0_d2 + 127) // 128 }} ; INC LR2 {{ (2 * in0_d2 + 127) // 128 - (in0_d2 + 127) // 128 }} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR1 ; SET LR14 CR0 ; DEC LR2 1 ;;
    DEC LR0 1 ; DEC LR1 1 ;;
channel:
{% if broadcast == 'row' %}
    SET LR1 CR0 ;;
    DEC LR1 1 ;;
{% elif broadcast == 'col' %}
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 ;;
{% endif %}
{% if in0_d3 // 2 > 0 %}
    SET LR3 CR1 ;;
row:
    {{ group(looping=(broadcast == 'none')) }}
{% if broadcast != 'none' %}
    INC LR3 1 ; BLT.S LR3 {{ cr.group_count }} row ;;
{% endif %}
{% endif %}
{% if in0_d3 % 2 %}
    {{ group(true) }}
{% endif %}
    INC LR4 1 ; BLT.S LR4 {{ cr.channels }} channel ;;
    HALT ;;
