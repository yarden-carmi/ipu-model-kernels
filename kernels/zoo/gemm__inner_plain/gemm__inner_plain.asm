{% set full = cr.ds_gemm ~ '.L' %}
{% set tail = cr.ds_gemm ~ '.H' %}
{% macro number(reg, value) %}
{% if value > 255 %}
    {{ number(reg, value // 2) }}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if value % 2 %}    INC {{ reg }} 1 ;;{% endif %}
{% else %}
    SET {{ reg }} CR0 ;;
{% if value %}    INC {{ reg }} {{ value }} ;;{% endif %}
{% endif %}
{% endmacro %}
{% macro mac(scalar, first=false) -%}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro weight() -%}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1
{%- endmacro %}
{% macro chunk(label, count) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ;;
{% if count > 1 %}
    DEC LR3 1 ; {{ weight() }} ;;
{{ label }}_lane:
    {{ mac('LR3') }} ; INC LR3 1 ; {{ weight() }} ; BLT.S LR3 LR7 {{ label }}_lane ;;
{% endif %}
    {{ mac('LR3') }}{% if count > 1 %} ; INC LR3 1{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; DEC LR8 1 ;;
row:
    SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR4 1 ; INC LR6 {{ tiles }} ;;
tile:
    SET LR2 LR8 ; {{ weight() }} ;;
    {{ mac('CR1', true) }} ;;
{% if k >= 128 %}
    {{ number('LR9', k // 128) }}
    {{ number('LR7', 125) }}
full_chunk:
    {{ chunk('full', 128) }}
    DEC LR9 1 ;;
    BNE LR9 CR0 full_chunk ;;
{% endif %}
{% if k % 128 %}
{% if k % 128 > 1 %}{{ number('LR7', (k % 128) - 3) if k % 128 > 2 else 'SET LR7 CR0 ;; DEC LR7 1 ;;' }}{% endif %}
{% if k % 128 == 1 %}    {{ weight() }} ;;{% endif %}
    {{ chunk('tail', k % 128) }}
{% endif %}
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR8 LR2 ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;

{# Repeat selected projection heads, transposing token rows into lanes. #}
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% for h in range(0, out1_d1, 2) %}
{% set channel = n - (out1_d1 // 2) * out1_d3 + (h // 2) * out1_d3 %}
    {{ number('LR11', out1_d3 * ((out1_d2 + 127) // 128)) }}
    ADD LR11 LR11 LR5 ;;
    {{ number('LR4', channel // 128) }}
    {{ number('LR7', channel % 128) }}
    {{ number('LR10', out1_d3) }}
repeat_channel_{{ h }}:
    SET LR2 LR4 ;;
    {{ number('LR6', (out1_d2 + 127) // 128) }}
repeat_tile_{{ h }}:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
    {{ number('LR3', 127) }}
{% if out1_d2 % 128 %}
    DEC LR6 1 ; BNE LR6 CR0 repeat_full_{{ h }} ;;
    {{ number('LR3', out1_d2 % 128 - 1) }}
    INC LR6 1 ; B repeat_lane_{{ h }} ;;
repeat_full_{{ h }}:
    INC LR6 1 ;;
{% endif %}
repeat_lane_{{ h }}:
    LD.MULT R0 LR2 {{ cr.out0 }} ;;
    INC LR2 {{ tiles }} ; BEQ LR3 CR0 repeat_last_{{ h }} ;;
repeat_pipe_{{ h }}:
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD14 LRD12 7 ; LD.MULT R0 LR2 {{ cr.out0 }} ; DEC LR3 1 ;;
    ADDBI LRD12 1 ; INC LR2 {{ tiles }} ; BNE LR3 CR0 repeat_pipe_{{ h }} ;;
repeat_last_{{ h }}:
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD14 LRD12 7 ;;
    DEC LR6 1 ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ full }} {{ cr.qf_out1 }}.L {{ cr.out1 }} LR5 ; INC LR5 1 ;;
{% if h + 1 < out1_d1 %}
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ full }} {{ cr.qf_out1 }}.L {{ cr.out1 }} LR11 ; INC LR11 1 ; BNE LR6 CR0 repeat_tile_{{ h }} ;;
{% else %}
    BNE LR6 CR0 repeat_tile_{{ h }} ;;
{% endif %}
    INC LR7 1 ; DEC LR10 1 ;;
    {{ number('LR3', 128) }}
    BNE LR7 LR3 repeat_next_{{ h }} ;;
    SET LR7 CR0 ; INC LR4 1 ;;
repeat_next_{{ h }}:
    BNE LR10 CR0 repeat_channel_{{ h }} ;;
{% if h + 1 < out1_d1 %}
    SET LR5 LR11 ;;
{% endif %}
{% endfor %}
    HALT ;;
