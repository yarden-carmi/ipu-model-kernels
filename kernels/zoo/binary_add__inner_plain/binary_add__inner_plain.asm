{# Gather the column of each source into the packed output row. #}
{% set groups = (out0_d1 + 63) // 64 %}
{% set chunks = (in0_d2 + 127) // 128 %}
{% macro literal(reg, n) %}
    SET {{ reg }} CR0 ;;
{% for bit in range(31, -1, -1) %}
{% if n >= 2 ** bit %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if (n // (2 ** bit)) % 2 %}    INC {{ reg }} 1 ;;{% endif %}
{% endif %}
{% endfor %}
{% endmacro %}
    {{ literal('LR9', groups) }}
    {{ literal('LR10', out0_d2 - 1) }}
    {{ literal('LR11', chunks) }}
    {{ literal('LR13', 63) }}
    SET LR6 CR0 ; SET LR7 CR0 ;;
group:
    SET LR4 CR0 ; SET LR8 LR7 ;;
column:
    SET LR3 LR6 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
element:
    MULT.EE LR4 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR5 1 ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR5 {{ cr.one }}.L ; ADD LR3 LR3 LR11 ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR5 LR13 element ;;
    SET LR14 LR8 ; ADD LR8 LR8 LR9 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR4 1 ; BLT.S LR4 LR10 column ;;
    INC LR7 1 ; INC LR6 64 ;;
    BLT.S LR7 LR9 group ;;
    HALT ;;
