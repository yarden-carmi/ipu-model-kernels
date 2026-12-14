{# One output row per spatial position. Seed it with in1, then add the
   packed in0 scalar for each channel directly into that accumulator lane. #}
{% macro group(name, stop, repeat=false) %}
{% if repeat %}{{ name }}_group:{% endif %}
    SET LR4 {{ cr.minus_one }} ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
{{ name }}_pixel:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 LR2 ; SET LR5 {{ cr.minus_one }} ; INC LR4 1 ;;
{% if in0_d1 > 1 %}
{{ name }}_channel:
    MULT.EE LR4 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.one }}.L ; ADD LR3 LR3 {{ cr.packed_rows }} ; INC LR5 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR5 {{ cr.channel_stop }} {{ name }}_channel ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.one }}.L ; INC LR5 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BLT.S LR4 {{ stop }} {{ name }}_next_pixel ;;
{% if repeat %}
    INC LR1 1 ; INC LR2 1 ; INC LR6 1 ; BLT.S LR6 LR14 {{ name }}_group ;;
    B {{ name }}_end ;;
{% else %}
    INC LR1 1 ; INC LR2 1 ; B {{ name }}_end ;;
{% endif %}
{{ name }}_next_pixel:
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 ; B {{ name }}_pixel ;;
{{ name }}_end:
{% endmacro %}

batch:
    SET LR6 CR0 ;;
{% if in0_d2 >= 9 %}
    {{ group('full', 'LR11', true) }}
{% endif %}
{% if in0_d2 % 9 %}
    {{ group('tail', 'LR12') }}
{% endif %}
    ADD LR2 LR2 LR10 ; INC LR7 1 ; BLT.S LR7 LR13 batch ;;
    HALT ;;
