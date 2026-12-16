{# Reduce channel lanes directly into each spatial output lane. #}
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
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{{ label }}_pixel:
{% if 128 < k <= 4096 %}
    SET LR4 LR13 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    INC LR4 3 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR2 1 ;;
{% for chunk in range((k + 127) // 128) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% if not loop.last %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR2 1 ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ;;
{% endif %}
{% endfor %}
{% else %}
{% if k <= 128 %}
    SET LR4 LR13 ;;
{{ label }}_chunk:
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
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ;;
{% endif %}
{% endif %}
    ADD LR2 LR2 {{ cr.row_step }} ;;
    INC LR6 1 ; DEC LR12 1 ; BNE LR12 CR1 {{ label }}_pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; DEC LR7 1 ; BNE LR7 CR1 {{ label }}_row ;;
{% endif %}
{% endmacro %}
{% macro group(label, cols) %}
{% set live = cols * out0_d3 %}
    {{ rowloop(label ~ '_full', live // 128, 128, cr.full) }}
    {{ rowloop(label ~ '_tail', 1 if live % 128 else 0, live % 128, cr.group_ds if cols == pack else cr.odd_ds) }}
{% endmacro %}
{% set pack = out0_d2 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    SET LR15 {{ cr.batches }} ;;
batch:
    SET LR13 CR0 ; SET LR8 {{ cr.n }} ;;
channel:
    SET LR11 LR10 ; SET LR2 LR10 ; SET LR1 CR0 ;;
    {{ number('LR3', in0_d2) }}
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
