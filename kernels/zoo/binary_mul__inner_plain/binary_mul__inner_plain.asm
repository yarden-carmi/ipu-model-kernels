{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro scatter(advance=false, prefetch=false) %}
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7
    {% if advance %}; ADDBI LRD12 1{% endif %}
    {% if prefetch %}; ADD LR4 LR4 {{ cr.ic }} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}
{% endmacro %}
{% macro tile(suffix, last_static=false) %}
    SET LR12 CR0 ; SET LR13 CR0 ; INC LR7 1 ;;
    SET LR0 CR0 ;;
    INC LR0 128 ;;
    BNE LR7 {{ cr.oc }} gather_{{ suffix }} ;;
    SET LR0 LR15 ;;
gather_{{ suffix }}:
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR0 CR1 singleton_{{ suffix }} ;;
    {{ scatter(prefetch=true) }} ; DEC LR0 1 ;;
    BEQ LR0 CR1 finish_{{ suffix }} ;;
    DEC LR0 1 ;;
gather_loop_{{ suffix }}:
    {{ scatter(advance=true, prefetch=true) }} ; DEC LR0 1 ; BLT.S CR1 LR0 gather_loop_{{ suffix }} ;;
finish_{{ suffix }}:
    {{ scatter(advance=true) }} ;;
    B gathered_{{ suffix }} ;;
singleton_{{ suffix }}:
    {{ scatter() }} ;;
gathered_{{ suffix }}:
    BEQ LR7 {{ cr.oc }} tail_{{ suffix }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; ADD LR4 LR4 {{ cr.ic }} ;;
{% if not last_static %}    B tile_{{ suffix }} ;;
{% else %}    B end_{{ suffix }} ;;
{% endif %}
tail_{{ suffix }}:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
end_{{ suffix }}:
{% endmacro %}
    SET LR14 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;;
{% endfor %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR3 CR0 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
batch:
    SET LR2 CR0 ; SET LR10 LR1 ; SET LR11 CR0 ;;
column:
    SET LR5 LR10 ; SET LR6 CR0 ;;
channel:
    SET LR4 LR5 ; SET LR7 CR0 ;;
{% if (out0_d2 + 127) // 128 <= 2 %}
{% for t in range((out0_d2 + 127) // 128) %}
    {{ tile('u' ~ t, true) }}
{% endfor %}
{% else %}
tile_r:
    {{ tile('r') }}
{% endif %}
    ADD LR5 LR5 {{ cr.channel_stride }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.channels }} channel ;;
    INC LR2 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 same_chunk ;;
    INC LR10 1 ;;
same_chunk:
    BLT.S LR2 LR8 column ;;
    SET LR6 CR0 ;;
next_batch_base:
    ADD LR1 LR1 {{ cr.channel_stride }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.channels }} next_batch_base ;;
    DEC LR9 1 ;;
    BLT.S CR0 LR9 batch ;;
    HALT ;;
