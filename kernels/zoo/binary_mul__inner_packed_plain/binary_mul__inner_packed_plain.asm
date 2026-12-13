{# LR0: cyclic slot and zero mask shift; LR1: loaded input row;
   LR2: last stored row; LR3: scalar lane; LR4: scale row. #}
{% set pack = 128 // in0_d3 %}
{% set groups = (in0_d2 + pack - 1) // pack %}
{% macro product(ds) %}
MULT.RC.VE LR0 LR3 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1
{%- endmacro %}
{% macro advance() %}
INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0
{%- endmacro %}
{% macro plane(label, next_plane) %}
{% if groups > 1 %}
    {{ product(cr.full) }} ; INC LR3 1 ; {{ advance() }} ;;
{% if groups > 2 %}
    SET LR5 CR0 ;;
{{ label }}_middle:
    {{ product(cr.full) }} ; {{ advance() }} ; INC LR5 1 ; BLT.S LR5 {{ cr.group_limit }} {{ label }}_middle ;;
{% endif %}
{% endif %}
    {{ product(cr.tail) }}{% if groups == 1 %} ; INC LR3 1{% endif %}{% if next_plane %} ; {{ advance() }} ; BLT.S LR3 LR6 {{ label }}{% endif %} ;;
{% endmacro %}
{% macro chunk(label, channels) %}
{% set limit = channels - 2 - (1 if groups == 1 else 0) %}
    LD.MULT R0 LR4 {{ cr.in1 }} ; SET LR3 CR0 ; SET LR6 CR0 ;;
    DEC LR3 1 ;{% if channels > 1 and limit < 0 %} DEC LR6 1 ;{% elif channels > 1 and limit > 0 %} INC LR6 {{ limit }} ;{% endif %} {{ advance() }} ;;
{% if channels > 1 %}
{{ label }}:
    {{ plane(label, true) }}
{% endif %}
    {{ plane(label ~ '_last', false) }}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ; SET LR4 CR0 ;;
{% if in0_d1 >= 128 %}
full_chunk:
    {{ chunk('full_plane', 128) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.chunk_limit }} full_chunk ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{ chunk('tail_plane', in0_d1 % 128) }}
{% endif %}
    HALT ;;
