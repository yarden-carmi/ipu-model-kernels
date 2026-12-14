{# Reduce channel lanes directly into each spatial output lane. #}
{% if 128 < k <= in0_d1 <= 256 and in0_d3 == out0_d3 and in0_d2 == out0_d2 and out0_d3 <= 32 %}
{# Keep the two coarse weight vectors resident. Stream the other digits
   and both activation chunks in the six dot words, without a chunk loop. #}
{% macro dot(slot, ra, rest='') %}
    MULT.RC.VV {{ slot }} {{ ra }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L{{ rest }} ;;
{% endmacro %}
{% macro digit(ptr, slot) %}LD.MULT.CYCLIC {{ ptr }} {{ cr.w }} {{ slot }}{% endmacro %}
{% macro pixel(next=false, loop_label='') %}
    {{ dot('LR0', 'R0', ' ; INC LR6 1 ; INC LR4 1 ; ' ~ digit('LR4', 'LR12')) }}
    {{ dot('LR11', 'R0', ' ; DEC LR4 1 ; INC LR3 1 ; LD.MULT R1 LR3 ' ~ cr.in0) }}
    {{ dot('LR12', 'R0', ' ; ' ~ digit('LR7', 'LR11')) }}
    {{ dot('LR1', 'R1', ' ; INC LR7 1 ; ' ~ digit('LR7', 'LR12') ~ (' ; ADD LR3 LR3 ' ~ cr.row_step if next else '')) }}
{% if next %}
    {{ dot('LR11', 'R1', ' ; DEC LR7 1 ; INC LR3 1 ; LD.MULT R0 LR3 ' ~ cr.in0) }}
    {{ dot('LR12', 'R1', ' ; ' ~ digit('LR4', 'LR11') ~ ' ; DEC LR15 1 ; BNE LR15 CR1 ' ~ loop_label) }}
{% else %}
    {{ dot('LR11', 'R1', ' ; DEC LR7 1') }}
    {{ dot('LR12', 'R1', ' ; INC LR10 2') }}
{% endif %}
{% endmacro %}
{% macro packed(label, rows, ds) %}
    SET LR3 LR10 ; SET LR6 CR0 ; SET LR4 LR9 ;;
    DEC LR6 1 ;;
    {{ digit('LR4', 'LR11') }} ;;
{% for i in range(3) %}
    MULT.RC.VE LR11 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ; INC LR4 {{ 2 if loop.last else 1 }} ; {{ digit('LR4', 'LR11') }} ;;
{% endfor %}
    SET LR7 LR4 ;;
    INC LR7 3 ;;
{% for y in range(rows) %}
{% if not loop.first %}
    SET LR3 LR10 ; {{ digit('LR4', 'LR11') }} ;;
{% endif %}
    LD.MULT R0 LR3 {{ cr.in0 }}{% if in0_d3 > 1 %} ; SET LR15 CR0{% endif %} ;;
{% if in0_d3 > 1 %}
    INC LR15 {{ in0_d3 - 1 }} ;;
{{ label }}_x_{{ y }}:
    {{ pixel(true, label ~ '_x_' ~ y) }}
{% endif %}
    {{ pixel() }}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR8 CR0 ; DEC LR5 1 ;;
    ADD LR11 LR1 LR1 ;;
    ADD LR12 LR11 LR1 ;;
    SET LR2 {{ cr.batches }} ;;
batch:
    SET LR9 CR0 ; SET LR14 {{ cr.n }} ;;
channel:
    {# LR8 is the batch base, LR9 the channel's constant base. #}
    SET LR10 LR8 ; SET LR4 LR9 ;;
    INC LR4 3 ; {{ digit('LR4', 'LR0') }} ;;
    INC LR4 3 ; {{ digit('LR4', 'LR1') }} ;;
{% if out0_d2 // 4 %}
    SET LR13 CR0 ;;
{% for bit in range(30, -1, -1) %}
{% if out0_d2 // 4 >= 2 ** bit %}
    ADD LR13 LR13 LR13 ;;
{% if (out0_d2 // 4 // (2 ** bit)) % 2 %}
    INC LR13 1 ;;
{% endif %}
{% endif %}
{% endfor %}
group:
    {{ packed('group', 4, cr.group_ds) }}
    DEC LR13 1 ; BNE LR13 CR1 group ;;
{% endif %}
{% if out0_d2 % 4 %}
    {{ packed('tail', out0_d2 % 4, cr.odd_ds) }}
{% endif %}
    ADD LR9 LR9 {{ cr.weight_stride }} ; DEC LR14 1 ; BNE LR14 CR1 channel ;;
    ADD LR8 LR8 {{ cr.batch_stride }} ; DEC LR2 1 ; BNE LR2 CR1 batch ;;
    HALT ;;
{% else %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for bit in range(30, -1, -1) %}
{% if value >= 2 ** bit %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if (value // (2 ** bit)) % 2 %}
    INC {{ reg }} 1 ;;
{% endif %}
{% endif %}
{% endfor %}
{% endmacro %}
{% macro rowloop(label, count, pixels, ds) %}
{% if count %}
    {{ number('LR7', count) }}
{{ label }}_row:
    SET LR4 LR13 ; SET LR6 CR0 ; SET LR12 CR0 ;;
    INC LR12 {{ pixels }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR4 LR13 ;;
{{ label }}_pixel:
{% if k <= 128 %}
    INC LR4 3 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% else %}
    SET LR4 LR13 ; SET LR14 {{ cr.chunks }} ;;
    INC LR4 3 ;;
{{ label }}_chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% endif %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR2 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% if k > 128 %}
    INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; DEC LR14 1 ; BNE LR14 CR1 {{ label }}_chunk ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; ADD LR2 LR2 {{ cr.row_step }} ; DEC LR3 1 ; BNE LR3 CR1 {{ label }}_next ;;
{% endif %}
{% if k > 128 %}
    ADD LR2 LR2 {{ cr.row_step }} ; DEC LR3 1 ; BNE LR3 CR1 {{ label }}_next ;;
{% endif %}
    ADD LR11 LR11 {{ cr.chunks }} ;;
    SET LR2 LR11 ;;
    {{ number('LR3', in0_d3) }}
{{ label }}_next:
    INC LR6 1 ; DEC LR12 1 ; SET LR4 LR13 ; BNE LR12 CR1 {{ label }}_pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; DEC LR7 1 ; BNE LR7 CR1 {{ label }}_row ;;
{% endif %}
{% endmacro %}
{% macro group(label, cols) %}
{% set live = cols * out0_d3 %}
    {{ rowloop(label ~ '_full', live // 128, 128, cr.full) }}
    {{ rowloop(label ~ '_tail', 1 if live % 128 else 0, live % 128, cr.group_ds if cols == pack else cr.odd_ds) }}
{% endmacro %}
{% set pack = 4 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    SET LR15 {{ cr.batches }} ;;
batch:
    SET LR13 CR0 ; SET LR8 {{ cr.n }} ;;
channel:
    SET LR11 LR10 ; SET LR2 LR10 ; SET LR1 CR0 ;;
    {{ number('LR3', in0_d3) }}
{% if out0_d2 // pack %}
    {{ number('LR9', out0_d2 // pack) }}
group_loop:
    {{ group('group', pack) }}
    DEC LR9 1 ; BNE LR9 CR1 group_loop ;;
{% endif %}
{% if out0_d2 % pack %}
    {{ group('odd', out0_d2 % pack) }}
{% endif %}
    ADD LR13 LR13 {{ cr.weight_stride }} ; DEC LR8 1 ; BNE LR8 CR1 channel ;;
    ADD LR10 LR10 {{ cr.batch_stride }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
{% endif %}
