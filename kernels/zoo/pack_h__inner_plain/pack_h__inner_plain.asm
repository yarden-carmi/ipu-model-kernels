{% set one = cr.full_one ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{# LR0 input row; LR1 left index; LR2 remainder; LR3 output height;
   LR4 output lane; LR5 output row; LR6 sample lane; LR7 working remainder;
   LR8 zero (mask shift); LR9 right input row. #}
{% macro plane(tag, right) %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR8 CR0 ;;
{{ tag }}_line:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    {% if in0_d1 > 128 %}
    ADD LR9 LR0 CR1 ; LD.MULT R1 LR9 {{ cr.in0 }} ;;
    {% endif %}
{{ tag }}_sample:
    {% if right %}
    SET LR6 LR1 ; SET LR7 LR2 ; BEQ LR1 LR13 {{ tag }}_weight ;;
    INC LR6 1 ;;
    {% else %}
    SET LR6 LR1 ; SUB LR7 LR10 LR2 ;;
    {% endif %}
{{ tag }}_weight:
    BEQ LR7 CR0 {{ tag }}_zero ;;
    BEQ LR7 LR10 {{ tag }}_unit ;;
    MULT.EE LR6 {{ cr.midpoint }} 0 LR8 {{ one }} {{ qi }} ; AGG.SUM.FIRST LR4 {{ one }} ;;
    {% for bit in ['half', 'quarter', 'eighth', 'sixteenth', 'bit5', 'bit6', 'bit7'] %}
    ADD LR7 LR7 LR7 ;;
    BLT.S LR7 LR10 {{ tag }}_skip_{{ bit }} ;;
    SUB LR7 LR7 LR10 ; MULT.EE LR6 {{ cr[bit] }} 0 LR8 {{ one }} {{ qi }} ; AGG.SUM LR4 {{ one }} ;;
{{ tag }}_skip_{{ bit }}:
    {% endfor %}
    B {{ tag }}_advance ;;
{{ tag }}_zero:
    MULT.EE LR6 CR0 0 LR8 {{ one }} {{ qi }} ; AGG.SUM.FIRST LR4 {{ one }} ; B {{ tag }}_advance ;;
{{ tag }}_unit:
    MULT.EE LR6 CR1 0 LR8 {{ one }} {{ qi }} ; AGG.SUM.FIRST LR4 {{ one }} ;;
{{ tag }}_advance:
    INC.MODP2 LR4 CR1 7 ; BNE LR4 {{ cr.tail }}.H {{ tag }}_position ;;
    ACTIVATE.QUANTIZE {{ act }} {{ cr.full_one }}.L {{ qo }} {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; SET LR4 CR0 ;;
{{ tag }}_position:
    BEQ LR3 LR12 {{ tag }}_next_line ;;
    INC LR3 1 ; ADD LR2 LR2 LR11 ;;
{{ tag }}_carry:
    BLT.S LR2 LR10 {{ tag }}_sample ;;
    SUB LR2 LR2 LR10 ; INC LR1 1 ; B {{ tag }}_carry ;;
{{ tag }}_next_line:
    ADD LR0 LR0 LR15 ;;
    BLT.S LR0 LR14 {{ tag }}_line ;;
    BEQ LR4 CR0 {{ tag }}_done ;;
    ACTIVATE.QUANTIZE {{ act }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{{ tag }}_done:
{% endmacro %}
    SET LR5 CR0 ;;
    {{ plane('left', false) }}
    {{ plane('right', true) }}
    HALT ;;
