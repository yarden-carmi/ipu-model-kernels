{# Transpose one spatial position at a time, loading consecutive channels. #}
{% set pack = 1 %}
{% macro chunk(n, tag, mask) %}
    SET LR3 LR9 ; SET LR7 {{ cr.before_lane_zero }} ; SET LR8 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{% if n <= 32 %}
{% for i in range(n) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; SUB LR7 LR7 {{ cr.before_lane_zero }}{% if not loop.last %} ; ADD LR3 LR3 {{ cr.groups }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
{% else %}
    INC LR8 {{ n }} ;;
{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; SUB LR7 LR7 {{ cr.before_lane_zero }} ; ADD LR3 LR3 {{ cr.groups }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; DEC LR8 1 ; BNE LR8 CR1 {{ tag }} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
{% macro spatial(tag, rows) %}
    SET LR10 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR10 {{ rows }} ;;
{{ tag }}_rows:
    SET LR11 CR0 ;;
{{ tag }}_width:
    SET LR9 LR12 ;;
{% for c in range(in0_d1 // 128) %}
    {{ chunk(128, tag ~ '_full' ~ c, cr.full_ds) }}
    ADD LR9 LR9 {{ cr.chunk_stride }} ;;
{% endfor %}
{% if in0_d1 % 128 %}
    {{ chunk(in0_d1 % 128, tag ~ '_tail', cr.tail_ds) }}
{% endif %}
    SUB LR5 LR5 {{ cr.before_lane_zero }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.width }} {{ tag }}_width ;;
    DEC LR10 1 ; BNE LR10 CR1 {{ tag }}_rows ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; DEC LR2 1 ;;
    SET LR6 CR0 ;;
batch:
    SET LR12 LR1 ;;
{% if in0_d2 // pack %}
    SET LR15 CR0 ;;
group:
    {{ spatial('group', pack) }}
    INC LR12 1 ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.full_groups }} group ;;
{% endif %}
{% if in0_d2 % pack %}
    {{ spatial('last', in0_d2 % pack) }}
{% endif %}
    ADD LR1 LR1 {{ cr.batch_stride }} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;
