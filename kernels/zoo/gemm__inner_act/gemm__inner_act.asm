{% macro weight() %}LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ; INC LR11 1{% endmacro %}
{% macro output() %}ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1{% endmacro %}
{% macro bias() %}
    {{ weight() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ weight() }} ;;
{%- endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR15 {{ cr.out0_d0 }} ; DEC LR5 1 ;;
{% if in0_d2 == 1 and in0_d3 == 1 %}
{% macro scalar(load_next) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if load_next %}; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1{% endif %} ;;
{%- endmacro %}
scalar_batch:
    SUB LR11 LR0 CR1 ;;
{% if blocks > 1 %}
    SET LR6 CR0 ;;
    INC LR6 {{ blocks - 1 }} ;;
scalar_block:
{% endif %}
    SUB LR4 LR8 CR1 ; SET LR7 CR0 ;;
    {{ bias() }}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ;;
{% if k > 32 %}
    INC LR7 {{ k - 2 }} ;;
scalar_reduce:
    {{ weight() }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; DEC LR7 1 ; BNE LR7 CR0 scalar_reduce ;;
    {{ weight() }} ;;
    {{ scalar(false) }}
{% else %}
{% for i in range(k) %}
    {{ weight() }} ;;
    {{ scalar(not loop.last) }}
{% endfor %}
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.packed }} LR0 ; SET LR2 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.packed }} LR0 ;;
{% macro scatter(count) %}
{% for j in range(count) %}
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; {{ output() }} {% if not loop.first %}; INC LR2 16{% endif %} ;;
{% endfor %}
{%- endmacro %}
{% if blocks > 1 %}
    BEQ LR6 CR0 scalar_tail ;;
    {{ scatter(8) }}
    DEC LR6 1 ; B scalar_block ;;
scalar_tail:
{% endif %}
    {{ scatter((n - 1) % 8 + 1) }}
    ADD LR8 LR8 {{ cr.batch_stride }} ; DEC LR15 1 ; BNE LR15 CR1 scalar_batch ;;
{% else %}
{% macro broadcast() %}LD.MULT R0 LR11 {{ cr.w }} ; INC LR11 1{% endmacro %}
{% macro next_pixel() %}LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.channel_stride }}{% endmacro %}
{% macro spatial_mac() %}MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% endmacro %}
spatial_batch:
    SUB LR9 LR0 CR1 ; SET LR6 {{ cr.n }} ;;
spatial_channel:
    SET LR12 LR8 ; SET LR13 {{ cr.in0_d2 }} ;;
spatial_row:
    SET LR7 {{ cr.tile_or_pair_span }} ;;
spatial_tile:
    SET LR11 LR9 ; SUB LR4 LR12 {{ cr.channel_stride }} ; SET LR14 CR0 ;;
    {{ bias() }}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ next_pixel() }} ;;
    {{ broadcast() }} {% if k > 32 %}; INC LR14 {{ k - 1 }}{% endif %} ;;
{% macro spatial_step(last) %}
    {{ spatial_mac() }} ; {{ broadcast() }} ;;
    {{ spatial_mac() }} {% if not last %}; {{ next_pixel() }}{% endif %} ;;
    {% if not last %}{{ broadcast() }} {% if k > 32 %}; DEC LR14 1 ; BNE LR14 CR1 spatial_reduce{% endif %} ;;{% endif %}
{%- endmacro %}
{% if k > 32 %}
spatial_reduce:
    {{ spatial_step(false) }}
    {{ spatial_step(true) }}
{% else %}
{% for i in range(k) %}{{ spatial_step(loop.last) }}{% endfor %}
{% endif %}
{% if tiles > 1 %}
    BNE LR7 CR1 spatial_full ;;
{% endif %}
    {{ output() }} ; INC LR12 1 ; DEC LR13 1 ; BNE LR13 CR1 spatial_row ;;
    SET LR9 LR11 ; DEC LR6 1 ; BNE LR6 CR1 spatial_channel ;;
    ADD LR8 LR8 {{ cr.batch_stride }} ; DEC LR15 1 ; BNE LR15 CR1 spatial_batch ;;
{% endif %}
    HALT ;;
{% if (in0_d2 > 1 or in0_d3 > 1) and tiles > 1 %}
spatial_full:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR12 1 ; DEC LR7 1 ; B spatial_tile ;;
{% endif %}
