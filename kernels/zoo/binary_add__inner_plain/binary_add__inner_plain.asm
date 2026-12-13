{# Both inputs are channel-contiguous; each output row spans spatial positions. #}
{% set step = (out0_d2 + 127) // 128 %}
{# For one spatial position, source rows can stay in R0 and R1 for the entire channel chunk. #}
{% macro resident_chunk(label, limit) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR2 CR0 ; SET LR10 LR11 ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ;;
{{ label }}:
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.ones }}.L ; INC LR4 1 ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR0 {{ cr.ones }}.L ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ones }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR2 1 ; INC LR10 1 ; BLT.S LR2 {{ limit }} {{ label }} ;;
    INC LR1 1 ;;
{% endmacro %}
{% if out0_d1 == 1 %}
    SET LR4 LR14 ; INC LR11 128 ;;
resident_batch:
    SET LR5 CR0 ;;
{% if out0_d2 // 128 %}
resident_full:
    {{ resident_chunk('resident_full_lane', 'LR13') }}
    INC LR5 1 ; BLT.S LR5 LR7 resident_full ;;
{% endif %}
{% if out0_d2 % 128 %}
    {{ resident_chunk('resident_tail_lane', 'LR15') }}
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{ cr.batches }} resident_batch ;;
    HALT ;;
{% else %}
{% macro point(next, label='', limit='', store='') %}
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.ones }}.L ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR3 1 ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR3 {{ cr.ones }}.L ; INC LR1 {{ step }} {% if next %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %}{% if label %} ; BLT.S LR3 {{ limit }} {{ label }}{% endif %}{% if store %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ store }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1{% endif %} ;;
{% endmacro %}
{% macro transpose_row(count, label, limit, mask) %}
    SET LR3 LR14 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if count > 1 %}
{{ label }}:
    {{ point(true, label, limit) }}
{% endif %}
    {{ point(false, store=mask) }}
{% endmacro %}
    SET LR4 LR14 ; SET LR8 CR0 ; SET LR9 CR0 ;;
batch:
    SET LR7 CR0 ; SET LR2 CR0 ; SET LR5 LR9 ;;
channel:
    SET LR1 LR5 ; SET LR6 CR0 ;;
{% if out0_d1 // 128 > 0 %}
block:
    {{ transpose_row(128, 'full_row', cr.full_limit, cr.full) }}
    INC LR6 1 ; BLT.S LR6 LR12 block ;;
{% endif %}
{% if out0_d1 % 128 %}
    {{ transpose_row(out0_d1 % 128, 'tail_row', cr.tail_limit, cr.tail) }}
{% endif %}
    INC LR7 1 ; INC LR2 1 ; BLT.S LR2 LR13 next_channel ;;
    SET LR2 CR0 ; INC LR5 1 ;;
next_channel:
    BLT.S LR7 {{ cr.channels }} channel ;;
    ADD LR9 LR9 {{ cr.batch_stride }} ; INC LR8 1 ; BLT.S LR8 {{ cr.batches }} batch ;;
    HALT ;;
{% endif %}
