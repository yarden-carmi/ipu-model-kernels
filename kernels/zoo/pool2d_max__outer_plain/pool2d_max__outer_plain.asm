    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
column:
    SET LR3 LR1 ;;
    DEC LR3 4 ;;
    BGE.S LR3 CR0 left_ok ;;
    SET LR3 CR0 ;;
left_ok:
    SET LR4 LR1 ;;
    INC LR4 5 ;;
    BLT.S LR4 {{ cr.in0_d2 }} right_ok ;;
    SET LR4 {{ cr.in0_d2 }} ;;
right_ok:
    ADD LR3 LR3 LR3 ; ADD LR4 LR4 LR4 ; SET LR9 CR0 ;;
horizontal_half:
    ADD LR5 LR3 LR9 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; INC LR5 2 ;;
horizontal_loop:
    BGE.S LR5 LR4 horizontal_store ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR5 2 ;;
    BEQ CR0 CR0 horizontal_loop ;;
horizontal_store:
    ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ cr.qf_in0 }}.L {{ cr.horizontal }} LR9 ;;
    INC LR9 1 ;;
    SET LR8 CR1 ;;
    INC LR8 1 ;;
    BLT.S LR9 LR8 horizontal_half ;;
{# Reduce each vertical window straight into its final lane. The destination
   increments on the first tap (AGG reads it after the LR update). #}
{% macro tap(first, updates) %}
    MULT.EE LR8 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; {{ 'AGG.MAX.FIRST' if first else 'AGG.MAX' }} LR2 {{ cr.one }}.L ; {{ updates }} ;;
{% endmacro %}
{% macro interior(label, end) %}
{{ label }}:
{{ tap(true, 'INC LR2 1 ; DEC LR8 7') }}
{% for i in range(7) %}
{{ tap(false, 'INC LR8 1') }}
{% endfor %}
{{ tap(false, 'INC LR8 1 ; BLT.S LR2 ' ~ end ~ ' ' ~ label) }}
{% endmacro %}
{% macro edge(label, top) %}
{{ label }}:
{% if top %}
    SET LR8 LR0 ; SET LR11 LR2 ;;
    INC LR11 4 ;;
{% else %}
    SET LR8 LR2 ; SET LR11 {{ cr.in0_d1 }} ;;
    DEC LR8 3 ; DEC LR11 2 ;;
{% endif %}
{{ tap(true, 'INC LR2 1') }}
{{ label }}_tap:
{{ tap(false, 'INC LR8 1 ; BLT.S LR8 LR11 ' ~ label ~ '_tap') }}
{% if top %}
    BLT.S LR2 LR12 {{ label }} ;;
{% else %}
    BEQ LR2 LR13 full_store ;;
    BLT.S LR2 LR15 {{ label }} ;;
{% endif %}
{% endmacro %}
    LD.MULT R0 LR0 {{ cr.horizontal }} ; SET LR2 LR0 ; SET LR12 LR0 ; SET LR13 LR0 ;;
    SET LR9 CR1 ; DEC LR2 1 ; INC LR12 3 ;;
    LD.MULT R1 LR9 {{ cr.horizontal }} ; INC LR13 127 ; SET LR15 {{ cr.in0_d1 }} ;;
    DEC LR15 1 ; SET LR10 {{ cr.in0_d1 }} ;;
    DEC LR10 5 ;;
{{ edge('top_edge', true) }}
    SET LR8 LR0 ;;
    INC LR8 7 ;;
    BLT.S LR10 LR13 short_interior ;;
{{ interior('full_interior', 'LR13') }}
    BEQ CR0 CR0 full_store ;;
{{ interior('short_interior', 'LR10') }}
    BEQ CR0 CR0 bottom_edge ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
    INC LR14 1 ;;
    BGE.S LR2 LR10 bottom_edge ;;
{{ interior('tail_interior', 'LR10') }}
{{ edge('bottom_edge', false) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
    INC LR1 1 ; INC LR14 1 ;;
    BLT.S LR1 {{ cr.in0_d2 }} column ;;
    HALT ;;
