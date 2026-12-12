{# The other view enumerates the backing storage with axis 0 fastest,
   then axis 1 and axis 2. Retile that walk at the output row boundaries. #}
{% set rem = out0_d0 * (out0_d1 % 256) % 128 %}
{% macro chunk(mask, label) %}
    SET LR4 CR0 ; LD.MULT R1 LR5 {{ cr.in1 }} ;;
{{ label }}_gather:
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; BEQ LR2 LR9 {{ label }}_cross ;;
    INC LR4 1 ; INC LR2 1 ; BLT.S LR4 LR8 {{ label }}_gather ;;
    B {{ label }}_add ;;
{{ label }}_cross:
    SET LR2 CR0 ; INC LR1 1 ; BLT.S LR1 {{ cr.input_last }} {{ label }}_load ;;
    B {{ label }}_check ;;
{{ label }}_load:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR9 LR12 {% if in0_d2 % 128 and in0_d2 > 128 %}; INC LR10 1{% endif %} ;;
{% if in0_d2 % 128 %}
{% if in0_d2 > 128 %}
    BEQ LR10 LR11 {{ label }}_short ;;
    BLT.S LR10 LR11 {{ label }}_check ;;
    SET LR10 CR0 ;;
    B {{ label }}_check ;;
{{ label }}_short:
{% endif %}
    SET LR9 LR13 ;;
{% endif %}
{{ label }}_check:
    BGE.S LR4 LR8 {{ label }}_add ;;
    INC LR4 1 ; B {{ label }}_gather ;;
{{ label }}_add:
    MULT.VE LR7 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}

    INC LR7 128 ; INC LR11 {{ (in0_d2 - 1) // 128 }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if in0_d2 <= 128 %}
    SET LR9 LR13 ;;
{% else %}
    INC LR9 127 ;;
{% endif %}
column:
{% if out0_d0 * out0_d1 >= 128 %}
    SET LR8 LR12 ;;
full:
    {{ chunk('CR15.L', 'full') }}
    INC LR5 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.tail_end }} full ;;
{% endif %}
{% if rem %}
    SET LR8 LR14 ;;
    {{ chunk(cr.tail ~ '.L', 'tail') }}
    INC LR5 1 ; INC LR6 1 ;;
{% endif %}
{% if out0_d1 % 256 %}
    BGE.S LR6 {{ cr.column_rows }} column_end ;;
zero:
    ACTIVATE.QUANTIZE identity {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; INC LR6 1 ; BLT.S LR6 LR15 zero ;;
{% endif %}
column_end:
    SET LR6 CR0 ; BLT.S LR5 {{ cr.end }} column ;;
    HALT ;;
