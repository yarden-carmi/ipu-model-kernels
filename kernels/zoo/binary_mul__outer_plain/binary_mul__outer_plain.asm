# Walk channels and spatial groups backwards so the destination byte can
# count down to zero. Keep the broadcast row in R0 throughout a block.
{% macro product(step=-1) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; ADDBI LRD10 {{ step }}
{%- endmacro %}

{% macro group(name, pixels, ds, branch) %}
    ADDB LRD10 {{ pixels }} ; SET LR5 {{ pixels }} ; DEC LR7 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; BEQ {{ pixels }} CR1 store_{{ name }} ;;
pixels_{{ name }}:
    {{ product() }} ; SUB LR3 LR3 {{ cr.blocks }} ; DEC LR5 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; BLT.S LR15 LR5 pixels_{{ name }} ;;
store_{{ name }}:
    {{ product() }} ; SUB LR3 LR3 {{ cr.blocks }} ; DEC LR4 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; {{ branch }} ;;
{% endmacro %}

{# For one or two groups, the next pixel can stay prefetched across stores.
   The first product also initializes the destination lane and loop count. #}
{% macro pipelined_group(name, pixels, count, ds, last) %}
    {{ product(pixels - 1) }} ; SUB LR3 LR3 {{ cr.blocks }} ; SET LR5 {{ count }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{% if pixels > 2 %}
more_{{ name }}:
    {{ product() }} ; SUB LR3 LR3 {{ cr.blocks }} ; DEC LR5 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; BLT.S LR15 LR5 more_{{ name }} ;;
{% endif %}
    {{ product() }} ; {% if last %}ADD LR3 LR1 {{ cr.last_pixel }}{% else %}SUB LR3 LR3 {{ cr.blocks }}{% endif %} ; DEC LR4 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}

{% set pack = 128 // in0_d3 %}
{% set fast = in0_d2 <= 2 * pack and in0_d3 >= 2 %}
    SET LR0 CR0 ; SET LR1 {{ cr.last_block }} ; SET LR2 LR14 ;;
    SET LR4 {{ cr.last_output }} ; SET LR15 CR1 ; SET LR10 CR0 ;;
    INC LR4 1 ; INC LR15 {{ 2 if fast else 1 }} ; SET LR11 CR0 ;;
block:
    SET LR8 CR0 ; SET LR9 CR0 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% if fast %}
    ADDB LRD8 LR2 ; ADD LR3 LR1 {{ cr.last_pixel }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
channel:
    {{ pipelined_group('tail', ((in0_d2 - 1) % pack + 1) * in0_d3, 'LR13', cr.tail_ds, in0_d2 <= pack) }}
    {% if in0_d2 > pack %}
    {{ pipelined_group('full', pack * in0_d3, 'LR12', cr.full_ds, true) }}
    {% endif %}
{% else %}
    ADDB LRD8 LR2 ;;
channel:
    ADD LR3 LR1 {{ cr.last_pixel }} ; SET LR7 {{ cr.groups }} ;;
    {{ group('tail', 'LR13', cr.tail_ds, 'BEQ LR7 CR0 channel_end') }}
full_group:
    {{ group('full', 'LR12', cr.full_ds, 'BLT.S CR0 LR7 full_group') }}
channel_end:
{% endif %}
    ADDBI LRD8 -1 ; DEC LR2 1 ; BLT.S CR0 LR2 channel ;;
    BEQ LR1 CR0 finished ;;
    SET LR2 CR0 ; DEC LR1 1 ;;
    INC LR2 127 ; BEQ CR0 CR0 block ;;
finished:
    HALT ;;
