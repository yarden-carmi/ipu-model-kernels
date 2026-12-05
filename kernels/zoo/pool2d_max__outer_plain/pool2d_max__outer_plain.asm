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
    ADD LR3 LR3 LR3 ; ADD LR4 LR4 LR4 ;;
    {# The fused branch sees LR5 before the increment. #}
    SET LR7 LR4 ;;
    DEC LR7 2 ;;
    SET LR10 {{ cr.in0_d2 }} ;;
    DEC LR10 4 ;;
    SET LR11 CR0 ;;
    INC LR11 4 ;;
    BLT.S LR1 LR11 horizontal_edge ;;
    BGE.S LR1 LR10 horizontal_edge ;;
{% for half in range(2) %}
    SET LR9 {{ 'CR0' if half == 0 else 'CR1' }} ;;
    ADD LR5 LR3 LR9 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% for tap in range(8) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; {{ 'ACC.MAX.FIRST' if tap == 0 else 'ACC.MAX' }} ; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 2 ;;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ cr.qf_in0 }}.L {{ cr.horizontal }} LR9 ;;
{% endfor %}
    BEQ LR0 LR0 horizontal_done ;;
horizontal_edge:
{% for half in range(2) %}
    SET LR9 {{ 'CR0' if half == 0 else 'CR1' }} ;;
    ADD LR5 LR3 LR9 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; INC LR5 2 ;;
    BGE.S LR5 LR4 horizontal_store_{{ half }} ;;
horizontal_loop_{{ half }}:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR5 2 ; BLT.S LR5 LR7 horizontal_loop_{{ half }} ;;
horizontal_store_{{ half }}:
    ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ cr.qf_in0 }}.L {{ cr.horizontal }} LR9 ;;
{% endfor %}
horizontal_done:
{# Reduce each vertical window straight into its final lane. The destination
   increments on the first tap (AGG reads it after the LR update). #}
{% macro tap(first, updates) %}
    MULT.EE LR8 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; {{ 'AGG.MAX.FIRST' if first else 'AGG.MAX' }} LR2 {{ cr.one }}.L ; {{ updates }} ;;
{% endmacro %}
{# Cover each clipped window with radius-one maxima whose centers are
   strictly inside the image. The bottom uses the mirrored cover. #}
{% macro edge(top) %}
{% if top %}
    SET LR2 LR0 ; SET LR8 CR1 ;;
    DEC LR2 1 ;;
{% else %}
    SET LR2 {{ cr.in0_d1 }} ; SET LR8 {{ cr.in0_d1 }} ;;
    DEC LR8 2 ;;
{% endif %}
{% set step = 'INC' if top else 'DEC' %}
{% for cover in [[1,3], [1,4], [1,4,5], [1,4,6]] %}
{% for center in cover %}
{% set next = cover[loop.index] if not loop.last else 1 %}
{% set move = step if next > center else ('DEC' if top else 'INC') %}
{{ tap(loop.first, (step ~ ' LR2 1 ; ' if loop.first else '') ~ move ~ ' LR8 ' ~ ((next - center) | abs)) }}
{% endfor %}
{% endfor %}
{% endmacro %}
{# Duplicate the two rows in the cyclic register to allow shifts across the
   128-lane boundary. Two three-tap passes form the nine-element window. #}
{% macro load_pair(base) %}
    SET LR5 CR0 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR5 {{ base }} LR6 ;;
    INC LR5 1 ; INC LR6 128 ;;
    LD.MULT.CYCLIC LR5 {{ base }} LR6 ;;
    DEC LR5 1 ; INC LR6 128 ;;
    LD.MULT.CYCLIC LR5 {{ base }} LR6 ;;
    INC LR5 1 ; INC LR6 128 ;;
    LD.MULT.CYCLIC LR5 {{ base }} LR6 ;;
{% endmacro %}
{% macro vector_max(center, shift) %}
    SET LR6 CR0 ;;
    INC LR6 {{ center - shift }} ;;
    MULT.RC.VE LR6 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ;;
    INC LR6 {{ shift }} ;;
    MULT.RC.VE LR6 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    INC LR6 {{ shift }} ;;
    MULT.RC.VE LR6 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
{% endmacro %}
{{ load_pair(cr.horizontal) }}
{{ vector_max(256, 1) }}
    ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ cr.qf_in0 }}.L {{ cr.vertical }} LR0 ;;
{{ vector_max(128, 1) }}
    SET LR9 CR1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ cr.qf_in0 }}.L {{ cr.vertical }} LR9 ;;
{{ load_pair(cr.vertical) }}
    LD.MULT R0 LR0 {{ cr.vertical }} ; SET LR9 CR1 ;;
    LD.MULT R1 LR9 {{ cr.vertical }} ;;
{{ vector_max(256, 3) }}
{{ edge(true) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
    INC LR14 1 ;;
{{ vector_max(128, 3) }}
{{ edge(false) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
    INC LR1 1 ; INC LR14 1 ;;
    BLT.S LR1 {{ cr.in0_d2 }} column ;;
    HALT ;;
