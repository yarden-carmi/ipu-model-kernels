{% macro gather_first(step_lane=false) %}
    MULT.EE LR2 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; LD.MULT R1 LR1 {{ cr.in1 }}{% if step_lane %} ; INC LR4 1{% endif %} ;;
{% endmacro %}
{% macro gather_second(prefetch, branch=false) %}
    MULT.EE LR3 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; ADD LR1 LR1 {{ cr.stride }} ; INC LR6 1{% if prefetch %} ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %}{% if branch %} ; BLT.S LR4 LR15 gather{% endif %} ;;
{% endmacro %}
{% macro store(mask) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR4 CR0 ;;
    INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;; INC LR13 128 ; INC LR14 2 ;;
{% if out0_d1 % 128 == 0 %}
    SET LR15 CR0 ;; INC LR15 126 ;;
{% endif %}
batch:
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
pair:
    SET LR4 CR0 ; SET LR7 CR0 ;;
column:
    ADD LR1 LR8 LR9 ; SET LR2 LR10 ; SET LR6 CR0 ;;
    ADD LR2 LR2 LR7 ;; SET LR3 LR2 ;; INC LR3 128 ;;
{% if out0_d1 % 128 == 0 %}
{# A column fills whole output rows. Count lanes in AGG's destination LR
   and put the back edge in the second product, leaving the final load peeled. #}
block:
    SET LR4 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR4 1 ;;
gather:
    {{ gather_first(true) }}
    {{ gather_second(true, true) }}
    {{ gather_first(true) }}
    {{ gather_second(false) }}
    {{ store(cr.tail) }}
    BLT.S LR6 {{ cr.dim1 }} block ;;
{% else %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
gather:
    {{ gather_first() }}
    {{ gather_second(true) }}
    INC LR4 1 ;;
    BLT.S LR4 LR13 no_store ;;
    {{ store(cr.tail) }}
no_store:
    BLT.S LR6 {{ cr.dim1 }} gather ;;
{% endif %}
    INC LR7 1 ;; BLT.S LR7 LR14 column ;;
{% if (2 * out0_d1) % 128 %}
    {{ store(cr.partial) }}
{% endif %}
    INC LR10 2 ; INC LR11 1 ;; BLT.S LR10 LR13 pair_next ;;
    SET LR10 CR0 ; INC LR9 1 ;;
pair_next:
    BLT.S LR11 {{ cr.pairs }} pair ;;
    ADD LR8 LR8 {{ cr.batch_stride }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.batches }} batch ;;
    HALT ;;
