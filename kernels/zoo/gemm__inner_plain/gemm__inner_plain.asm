{% set full = cr.sizes ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set chunks = (k + 127) // 128 %}
{% set reuse = not bias and chunks <= 4 %}
{% set slots = ['LR0', 'LR11', 'LR12', 'LR13'] %}
{% macro dot(slot, first, more) %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR10 {{ full }} ; INC LR8 1{% if more %} ; LD.MULT R0 LR8 {{ cr.w }}{% endif %} ;;
{% endmacro %}
{% macro chunk(next) %}
    LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ full }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ full }} ; INC LR8 1{% if next %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
{% if reuse and chunks > 1 %}
    SET LR11 {{ cr.counts }}.H ;;
{% if chunks > 2 %}
    ADD LR12 LR11 LR11 ;;
{% endif %}
{% if chunks > 3 %}
    ADD LR13 LR12 LR11 ;;
{% endif %}
{% endif %}
head_loop:
    SET LR6 CR0 ; SET LR7 LR3 ;;
row_loop:
    SET LR8 LR7 ; SET LR9 LR2 ; SET LR10 CR0 ;;
{% if reuse %}
{# Keep the K chunks resident across all output channels for this row. #}
{% for slot in slots[:chunks] %}
    {% if not loop.first %}INC LR9 1 ; {% endif %}LD.MULT.CYCLIC LR9 {{ cr.in0 }} {{ slot }} ;;
{% endfor %}
channel_loop:
    INC LR8 2 ; LD.MULT R0 LR8 {{ cr.w }} ;;
{% for slot in slots[:chunks] %}
    {{ dot(slot, loop.first, true) }}
    {{ dot(slot, false, not loop.last) }}
{% endfor %}
{% else %}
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
