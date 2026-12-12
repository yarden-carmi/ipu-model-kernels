{% set full = cr.sizes ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% if not bias and k == in0_d2 and k <= 512 and n == out0_d1 * out0_d3 and out0_d3 <= 128 and in0_d0 == 1 and in0_d1 == out0_d2 %}
{# Keep the K chunks resident. Only weight digits stream through R0;
   each full-lane product reduces directly into its output channel. #}
{% set chunks = (k + 127) // 128 %}
{% set slots = ['LR0', 'LR11', 'LR12', 'LR13'] %}
{% macro resident_dot(last_channel) %}
{% for d in range(2 * chunks) %}
    MULT.RC.VV {{ slots[d // 2] }} R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR10 {{ full }}{% if loop.first %} ; INC LR10 1{% endif %} ; INC LR8 {{ 3 if loop.last and not last_channel else 1 }}{% if not (loop.last and last_channel) %} ; LD.MULT R0 LR8 {{ cr.w }}{% endif %}{% if loop.last %}{% if last_channel %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR4{% else %} ; BLT.S LR10 {{ cr.fast_last }} resident_channel{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR11 CR0 ;;
{% if chunks > 1 %}
    INC LR11 128 ;;
{% endif %}
{% if chunks > 2 %}
    SET LR12 LR11 ;;
    INC LR12 128 ;;
{% endif %}
{% if chunks > 3 %}
    SET LR13 LR12 ;;
    INC LR13 128 ;;
{% endif %}
resident_head:
    SET LR6 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
resident_row:
    SET LR8 LR3 ; SET LR10 CR0 ;;
    INC LR8 2 ; DEC LR10 1 ;;
    LD.MULT R0 LR8 {{ cr.w }} ;;
{% for slot in slots[:chunks] %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} {{ slot }} ; INC LR2 1 ;;
{% endfor %}
{% if out0_d3 > 1 %}
resident_channel:
    {{ resident_dot(false) }}
{% endif %}
    {{ resident_dot(true) }}
    INC LR4 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.height_last }} resident_row ;;
    SET LR3 LR8 ; INC LR5 1 ; BLT.S LR5 {{ cr.tap_step }} resident_head ;;
    HALT ;;
{% elif k <= 4096 and k == in0_d2 and n == out0_d1 * out0_d3 and out0_d3 <= 128 %}
{# Prefetch the next channel's bias while finishing the current dot. #}
{% set chunks = (k + 127) // 128 %}
{% macro dot(last_channel) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR10 {{ cr.sizes }}.H ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ cr.sizes }}.H ; INC LR8 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
{% for c in range(chunks) %}
    LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ full }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ full }} ; INC LR8 1{% if not loop.last %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0{% elif not last_channel %} ; SET LR9 LR2 ; LD.MULT R0 LR8 {{ cr.w }}{% endif %} ;;
{% endfor %}
{% if not last_channel %}
    INC LR10 1 ; BLT.S LR10 {{ cr.fast_last }} channel_dot ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
head_dot:
    SET LR6 CR0 ; SET LR2 CR0 ;;
row_dot:
    SET LR8 LR3 ; SET LR10 CR0 ; SET LR9 LR2 ; LD.MULT R0 LR3 {{ cr.w }} ;;
{% if out0_d3 > 1 %}
channel_dot:
    {{ dot(false) }}
{% endif %}
    {{ dot(true) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR6 1 ; ADD LR2 LR2 {{ cr.batch_rows }} ; BLT.S LR6 {{ cr.height_last }} row_dot ;;
    SET LR3 LR8 ; INC LR5 1 ; BLT.S LR5 {{ cr.tap_step }} head_dot ;;
    HALT ;;
{% else %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for i in range(value.bit_length()-1,-1,-1) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if (value // 2**i) % 2 %}    INC {{ reg }} 1 ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro chunk(next) %}
    LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ full }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ full }} ; INC LR8 1{% if next %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
head_loop:
    SET LR6 CR0 ; SET LR7 LR3 ;;
row_loop:
    SET LR8 LR7 ; SET LR9 LR2 ; SET LR10 CR0 ;;
channel_loop:
    SET LR9 LR2 ;;
    LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR10 {{ cr.sizes }}.H ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ cr.sizes }}.H ; INC LR8 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
{% if (k + 127) // 128 <= 32 %}
{% for i in range((k + 127) // 128) %}
    {{ chunk(not loop.last) }}
{% endfor %}
{% else %}
    SET LR11 CR0 ;;
chunk_loop:
    LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ full }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ full }} ; INC LR8 1 ; INC LR9 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.counts }}.L chunk_more ;;
{% endif %}
    INC LR10 1 ; BLT.S LR10 {{ cr.width }} channel_loop ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
    ADD LR2 LR2 {{ cr.batch_rows }} ; INC LR6 1 ; BLT.S LR6 {{ cr.height_last }} row_loop ;;
    SET LR2 CR0 ; SET LR3 LR8 ; INC LR5 1 ; BLT.S LR5 {{ cr.tap_step }} head_loop ;;
    HALT ;;
{% if (k + 127) // 128 > 32 %}
chunk_more:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; B chunk_loop ;;
{% endif %}
{% endif %}
