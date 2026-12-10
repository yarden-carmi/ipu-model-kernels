{# Gather one lane from each packed input row into the transposed output. #}
{% set full = cr.ds_pair ~ '.H' %}
{% macro clear() %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endmacro %}
{% macro column(n) %}
    SET LR3 LR2 ; SET LR4 LR13 ; SET LR12 CR0 ;;
    SET LR14 CR0 ;;
height_{{ n }}:
    BGE.S LR13 {{ cr.width }} skip_{{ n }} ;;
    SET LR5 LR4 ; SET LR6 LR3 ;;
normalize_{{ n }}:
    BLT.S LR5 {{ cr.lanes }} ready_{{ n }} ;;
    SUB LR5 LR5 {{ cr.lanes }} ; INC LR6 1 ; B normalize_{{ n }} ;;
ready_{{ n }}:
    SET LR8 CR0 ; SET LR9 CR0 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    ADDB LRD8 LR5 ;;
    MULT.VE LR0 {% if in0_d3 == 32 or in0_d3 == 1500 %}CR1{% else %}{{ cr.nx_scale }}{% endif %} 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ;;
skip_{{ n }}:
    INC LR7 1 ; ADDBI LRD10 1 ;;
    BNE LR7 {{ cr.lanes }} not_full_{{ n }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    {{ clear() }}
    SET LR7 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
not_full_{{ n }}:
    INC LR12 1 ; INC.MODP2 LR14 CR1 2 ; ADD LR4 LR4 {{ cr.width }} ;;
    BNE LR14 CR0 no_group_{{ n }} ;;
    ADD LR3 LR3 {{ cr.group_stride }} ; SET LR4 LR13 ;;
no_group_{{ n }}:
    BLT.S LR12 {{ cr.height }} height_{{ n }} ;;
    INC LR13 1 ;;
{% endmacro %}

{% if in0_d2 == 32 and in0_d3 == 32 %}
{# Four packed input rows are consumed from each load. #}
{% macro short_column(n) %}
    SET LR3 LR2 ; SET LR12 CR0 ;;
short_group_{{ n }}:
    SET LR8 CR0 ; SET LR9 CR0 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    ADDB LRD8 LR13 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ;;
    {% for slot in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; ADDBI LRD8 32 ; ADDBI LRD10 1 ;;
    {% endfor %}
    ADDBI LRD10 1 ; INC LR3 1 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.short_groups }} short_group_{{ n }} ;;
    INC LR13 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
short_plane:
    SET LR13 CR0 ;;
short_pair:
    SET LR10 CR0 ; SET LR11 CR0 ;;
    {{ clear() }}
    {{ short_column(0) }}
    {{ short_column(1) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BLT.S LR13 {{ cr.width }} short_pair ;;
    ADD LR2 LR2 {{ cr.plane_stride }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.planes }} short_plane ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
plane:
    SET LR13 CR0 ;;
pair:
    SET LR7 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    {{ clear() }}
    {{ column(0) }}
    {{ column(1) }}
    BEQ LR7 CR0 no_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
no_tail:
    BLT.S LR13 {{ cr.width }} pair ;;
    ADD LR2 LR2 {{ cr.plane_stride }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.planes }} plane ;;
    HALT ;;
{% endif %}
