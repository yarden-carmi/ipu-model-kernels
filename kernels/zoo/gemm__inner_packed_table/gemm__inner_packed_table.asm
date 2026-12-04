{% macro panel(count, looped=false) %}
    SET LR7 LR1 ; SET LR8 LR15 ; LD.MULT R0 LR5 {{ cr.coeff }} ;;
    INC LR5 1 ; LD.MULT R1 LR5 {{ cr.coeff }} ;;
{% for j in range(count) %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; ADD LR4 LR4 {{ cr.plane }}{% if loop.first %} ; INC LR5 1{% endif %} ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1
    {%- if not loop.last or looped %} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0{% endif %}
    {%- if loop.last and looped %} ; DEC LR6 1 ; BNE LR6 CR1 reduce{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 127 ;;
    SET LR13 CR0 ; SET LR14 {{ cr.in0_d0 }} ; DEC LR9 1 ;;
{% for i in range(5) %}
    {% if i %}INC LR1 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut }} LR1 ;;
{% endfor %}
    SUB LR1 LR0 CR1 ;;
batch:
    SET LR2 CR0 ; SET LR10 {{ cr.n }} ;;
channel:
    SET LR11 LR13 ; SET LR12 {{ cr.plane }} ;;
block:
    SET LR5 LR2 ; SET LR4 LR11 ; LD.MULT R0 LR5 {{ cr.coeff }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.coeff }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    SET LR6 {{ cr.panels }} ;;
{% if k > 8 %}
reduce:
    {{ panel(8, true) }}
{% endif %}
    {{ panel((k - 1) % 8 + 1) }}
finish:
    INC LR11 1 ; DEC LR12 1 ; BNE LR12 CR1 full_store ;;
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ;;
    SET LR2 LR5 ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
    SUB LR7 LR4 LR11 ;;
    INC LR7 1 ;;
    ADD LR13 LR13 LR7 ;;
    DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;
full_store:
    ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; B block ;;
