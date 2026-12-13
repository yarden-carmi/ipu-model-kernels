{# Two adjacent input rows form one packed output row. #}
{% macro gather(label) %}
    SET LR6 LR15 ; LD.MULT R0 LR1 {{cr.in0}} ; INC LR1 1 ;;
{{label}}:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ; INC LR6 1 ; BLT.S LR6 {{cr.width}} {{label}} ;;
{% endmacro %}
{% macro copy64(second) %}
    SET LR8 {{cr.idx0}} ; SET LR9 {{cr.idx1}} ; LD.MULT R0 LR1 {{cr.in0}} ; INC LR1 1 ;;
    SET LR10 {{cr.idx0}} ; SET LR11 {{cr.idx1}} ;;
{% if second %}
    ADDBI LRD10 64 ;;
{% endif %}
{% for i in range(8) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD8 LRD10 0 {% if i %}; ADDBI LRD8 8 ; ADDBI LRD10 8{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ; DEC LR2 1 ;;
    SET LR15 CR0 ;;
    DEC LR15 1 ;;
plane:
{% if in0_d2 // 2 %}
    SET LR4 CR0 ;;
pair:
{% if in0_d3 == 64 %}
    {{copy64(false)}}
    {{copy64(true)}}
{% else %}
    SET LR5 LR15 ;;
    {{gather('first_row')}}
    {{gather('second_row')}}
{% endif %}
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{cr.groups}} pair ;;
{% endif %}
{% if in0_d2 % 2 %}
    SET LR5 LR15 ;;
    {{gather('last_row')}}
    ACTIVATE.QUANTIZE identity {{cr.odd}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{cr.planes}} plane ;;
    HALT ;;
